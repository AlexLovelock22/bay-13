# Shows the road map at localhost, and writes each box that's clicked into ROADMAP.html: a page opened straight from the disk can't.
# Only this computer can reach it. "Road map.bat" runs it.
param([string]$File = (Join-Path $PSScriptRoot "..\ROADMAP.html"), [int]$Port = 8479, [switch]$Quiet)

$ErrorActionPreference = "Stop"
$File = (Resolve-Path $File).Path
$here = "http://localhost:$Port"
$host.UI.RawUI.WindowTitle = "Bay 13 road map"
$listener = New-Object System.Net.HttpListener
$listener.Prefixes.Add("$here/")
try { $listener.Start() } catch { # it's running already
	Start-Process "$here/"
	exit
}
if (-not $Quiet) { Start-Process "$here/" }
Write-Host "The road map is at $here. Boxes save as they're clicked. Close this window when you're done."

$utf8 = New-Object System.Text.UTF8Encoding $false
while ($true) {
	$to = $listener.GetContext()
	$code = 200
	$says = ""
	try {
		if ($to.Request.HttpMethod -eq "POST") {
			if ($to.Request.Headers["Origin"] -ne $here) { throw "That didn't come from the road map." } # some other site's page
			$sent = (New-Object System.IO.StreamReader $to.Request.InputStream, $utf8).ReadToEnd()
			$text = [System.IO.File]::ReadAllText($File, $utf8)
			foreach ($line in $sent -split "\n") { # box=state
				if ($line -cnotmatch "^([a-z0-9-]+)=(todo|drawn|done)$") { throw "That isn't a box." }
				$find = 'data-box="' + $Matches[1] + '" data-state="'
				$state = $Matches[2]
				if (-not $text.Contains($find)) { throw "The file has changed: reload the page." }
				$text = [regex]::Replace($text, [regex]::Escape($find) + "\w+", $find + $state)
			}
			[System.IO.File]::WriteAllText($File, $text, $utf8)
		} elseif ($to.Request.Url.AbsolutePath -eq "/") {
			$says = [System.IO.File]::ReadAllText($File, $utf8)
		} else { $code = 404 }
	} catch {
		$code = 400
		$says = $_.Exception.Message
	}
	try {
		$bytes = $utf8.GetBytes($says)
		$to.Response.StatusCode = $code
		$to.Response.ContentType = "text/html; charset=utf-8"
		$to.Response.Headers["Cache-Control"] = "no-store"
		$to.Response.OutputStream.Write($bytes, 0, $bytes.Length)
		$to.Response.Close()
	} catch {} # the page went before it was answered
}
