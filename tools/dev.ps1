# Everything Bay 13 needs, on this computer: the database, the accounts service and a match server. None of it is the live server's, and
# nothing here can touch that. "Development server.bat" starts it. Options after it go to the match server, such as --fill=3.
# It's all kept in builds\dev. Delete builds\dev\data to start again with an empty database.
# Playing from Godot's editor starts it too (start.gd), once this has been run by hand: -Until is the game's process, and it all stops with that.
#   -Check runs the accounts service's own checks instead (accounts\check)
[CmdletBinding(PositionalBinding = $false)] # or an option after it is taken for -Until
param([switch]$Check, [int]$Until, [Parameter(ValueFromRemainingArguments = $true)][string[]]$Options)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
$dev = Join-Path $root 'builds\dev'
$bin = Join-Path $dev 'pgsql\bin'
$data = Join-Path $dev 'data'
$secret = Join-Path $dev 'password.txt'
$POSTGRES = '18.7-1' # the live one is postgres:18 (docker\bay13-database.xml): keep the first number the same
$DATABASE = 54813
$ACCOUNTS = 8480
$MATCHES = 8442
$started = @()

function Invoke-Tool([string]$name, [string[]]$with) {
	# In a window of its own that's never shown, so Ctrl+C here doesn't reach the database
	$ran = Start-Process (Join-Path $bin $name) -ArgumentList $with -WindowStyle Hidden -PassThru
	$null = $ran.Handle # or it forgets how it ended
	$ran.WaitForExit()
	return $ran.ExitCode
}

# Windows' own commands for this take seconds to get going
function Test-Port([int]$port, [switch]$Udp) {
	$all = [Net.NetworkInformation.IPGlobalProperties]::GetIPGlobalProperties()
	return [bool]($(if ($Udp) { $all.GetActiveUdpListeners() } else { $all.GetActiveTcpListeners() }) | Where-Object Port -eq $port)
}

# Whether the accounts service has changed since it was last built here.
function Test-Stale([string]$built) {
	if (-not (Test-Path $built)) { return $true }
	$when = (Get-Item $built).LastWriteTime
	$from = Get-ChildItem "$root\accounts" -Recurse -File | Where-Object FullName -notmatch '\\accounts\\((check|bin|obj)\\)'
	return [bool](@($from) + (Get-Item "$root\accounts", "$root\accounts\sql") | Where-Object LastWriteTime -gt $when)
}

function Find-Godot {
	if ($env:GODOT) { return $env:GODOT }
	$found = Get-ChildItem "$env:USERPROFILE\Downloads" -Directory -Filter 'Godot_v4.7*' | ForEach-Object { Get-ChildItem $_.FullName -Recurse -Depth 2 -File -Filter 'Godot_v4.7*_console.exe' } | Sort-Object Name -Descending | Select-Object -First 1
	if (-not $found) { throw "Can't find Godot 4.7. Set GODOT to where its console exe is." }
	return $found.FullName
}

$game = if ($Until) { Get-Process -Id $Until -ErrorAction SilentlyContinue }
if ($Until) {
	if (-not $game) { exit 0 }
	# The last game's may still be stopping, or there's another game open that has them
	$turn = New-Object Threading.Mutex $false, 'Bay13DevelopmentServer'
	try { while (-not $turn.WaitOne(300)) { if ($game.HasExited) { exit 0 } } } catch [Threading.AbandonedMutexException] { } # its window was closed, so it's ours now
	if (Test-Port $ACCOUNTS) { exit 0 } # it's running in a window of its own
}

try {
	New-Item -ItemType Directory -Force $dev | Out-Null
	Set-Content (Join-Path $root 'builds\.gdignore') '' # or Godot looks through it all
	if (-not (Test-Path "$bin\postgres.exe")) {
		# Windows' own curl and tar, as Git has others. Each step only counts once it's finished
		$zip = Join-Path $dev "postgres-$POSTGRES.zip"
		if (-not (Test-Path $zip)) {
			Write-Host 'Fetching PostgreSQL (390 MB, only this once)...'
			& "$env:SystemRoot\System32\curl.exe" -fsS --retry 3 -o "$zip.part" "https://get.enterprisedb.com/postgresql/postgresql-$POSTGRES-windows-x64-binaries.zip"
			if ($LASTEXITCODE) { throw "Couldn't fetch PostgreSQL." }
			Move-Item "$zip.part" $zip
		}
		$new = Join-Path $dev 'unpacking'
		if (Test-Path $new) { Remove-Item -Recurse -Force $new }
		New-Item -ItemType Directory $new | Out-Null
		& "$env:SystemRoot\System32\tar.exe" -xf $zip -C $new pgsql/bin pgsql/lib pgsql/share
		if ($LASTEXITCODE) { throw "Couldn't unpack PostgreSQL. Delete $zip and try again." }
		Move-Item "$new\pgsql" (Join-Path $dev 'pgsql')
		Remove-Item $new
		Remove-Item $zip
	}
	if (-not (Test-Path "$data\PG_VERSION")) {
		$bytes = New-Object byte[] 24
		[Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($bytes)
		[IO.File]::WriteAllText($secret, [BitConverter]::ToString($bytes).Replace('-', '').ToLower())
		if (Invoke-Tool 'initdb.exe' @('-D', "`"$data`"", '-U', 'bay13', '-E', 'UTF8', '--locale=C', '--auth=scram-sha-256', "--pwfile=`"$secret`"")) { throw "Couldn't make the database." }
	}
	if (Invoke-Tool 'pg_ctl.exe' @('status', '-D', "`"$data`"")) { # it may be running already
		if (Invoke-Tool 'pg_ctl.exe' @('start', '-w', '-D', "`"$data`"", '-l', "`"$dev\database.log`"", '-o', "`"-p $DATABASE -c listen_addresses=127.0.0.1`"")) { throw "Couldn't start the database: see builds\dev\database.log" }
		$ours = $true
	}
	$env:BAY13_DATABASE_HOST = '127.0.0.1'
	$env:BAY13_DATABASE_PORT = "$DATABASE"
	$env:BAY13_DATABASE_PASSWORD = [IO.File]::ReadAllText($secret)
	$env:BAY13_DATABASE_NAME = 'postgres' # there from the start
	$env:ASPNETCORE_URLS = "http://localhost:$ACCOUNTS"
	$env:BAY13_ADDRESS = "http://localhost:$ACCOUNTS"
	$env:BAY13_PRETEND = 'yes'
	# What match servers prove themselves to the accounts service with. It's kept, so one the game started (Advanced, net/lobby.gd) can pay too,
	# and one that's still running from last time still can
	$shared = Join-Path $dev 'match_key.txt'
	if (-not (Test-Path $shared)) {
		$bytes = New-Object byte[] 32
		[Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($bytes)
		[IO.File]::WriteAllText($shared, [BitConverter]::ToString($bytes).Replace('-', '').ToLower())
	}
	$env:BAY13_MATCH_KEY = [IO.File]::ReadAllText($shared)
	$env:BAY13_ACCOUNTS = "http://localhost:$ACCOUNTS"
	$env:DOTNET_CLI_TELEMETRY_OPTOUT = '1'
	$env:DOTNET_NOLOGO = '1'
	Set-Location "$root\accounts" # where global.json says which .NET to use
	if (-not (& dotnet --list-sdks | Where-Object { $_ -like '10.*' })) { throw 'The accounts service needs .NET 10. To get it: winget install --id Microsoft.DotNet.SDK.10 --exact' }

	if ($Check) {
		& dotnet run --project "$root\accounts\check\Check.csproj" -v q
		$code = $LASTEXITCODE
	} else {
		if (Test-Port $ACCOUNTS) { throw "Something's using port $ACCOUNTS already. Is this running in another window?" }
		if (Test-Port $MATCHES -Udp) {
			Write-Host "There's a match server on this computer already, so that one's left as it is. It doesn't have this accounts service's key, so it won't know who anyone is."
		} else {
			$started += Start-Process (Find-Godot) -ArgumentList (@('--headless', '--path', "`"$root`"", 'res://net/server.tscn', '--', "--port=$MATCHES") + @($Options | Where-Object { $_ })) -NoNewWindow -PassThru
		}
		$built = "$dev\accounts\built.txt" # as old as what it was built from, not as the building
		if (Test-Stale $built) {
			$now = Get-Date
			& dotnet publish "$root\accounts\Accounts.csproj" -c Release -o "$dev\accounts" -v q
			if ($LASTEXITCODE) { throw "The accounts service doesn't build." }
			Set-Content $built 'When this was last changed is when the accounts service was last built (tools/dev.ps1)'
			(Get-Item $built).LastWriteTime = $now
		}
		$started += Start-Process dotnet -ArgumentList "`"$dev\accounts\Accounts.dll`"" -NoNewWindow -PassThru
		if (-not (Test-Path "$root\server.cfg")) { # which is never in Git, so the game people have can't get it
			Set-Content "$root\server.cfg" "; PLAY joins this computer's development server, and so does signing in. Delete this file to join the live one.`r`n[join]`r`naddress=`"127.0.0.1:$MATCHES`"`r`naccounts=`"http://localhost:$ACCOUNTS`"" -Encoding ascii
			Write-Host 'Made server.cfg: PLAY joins this computer now, when the game is run from the project. Delete it to join the live server.'
		}
		Write-Host $(if ($game) { 'It all stops when the game does.' } else { 'Ctrl+C stops it all.' })
		while (-not ($started | Where-Object HasExited) -and -not ($game -and $game.HasExited)) { Start-Sleep -Milliseconds 300 }
		if ($game -and $game.HasExited) {
			$code = 0
		} else {
			Write-Host 'One of them has stopped, so the rest are stopping too.'
			$code = 1
		}
	}
} catch {
	Write-Host $_.Exception.Message -ForegroundColor Red
	$code = 1
} finally {
	foreach ($one in $started) { if (-not $one.HasExited) { & taskkill.exe /T /F /PID $one.Id *> $null } }
	if ($ours) { $null = Invoke-Tool 'pg_ctl.exe' @('stop', '-m', 'fast', '-D', "`"$data`"") }
}
if ($code -and $game) { # nobody's looking at this window, so leave what went wrong in it for as long as they're playing
	Write-Host 'The servers have stopped. This is why.' -ForegroundColor Red
	$game.WaitForExit()
}
exit $code
