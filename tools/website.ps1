# Shows the website (website/) at localhost: its pages can't load their 3D when they're opened straight from the disk.
# Only this computer can reach it. "Website.bat" runs it.
param([int]$Port = 8482, [switch]$Quiet)

$ErrorActionPreference = "Stop"
$folder = (Resolve-Path (Join-Path $PSScriptRoot "..\website")).Path
$here = "http://localhost:$Port"
try { $host.UI.RawUI.WindowTitle = "Bay 13 website" } catch {}
$listener = New-Object System.Net.HttpListener
$listener.Prefixes.Add("$here/")
try { $listener.Start() } catch { # it's running already
	if (-not $Quiet) { Start-Process "$here/" }
	exit
}
if (-not $Quiet) { Start-Process "$here/" }
Write-Host "The website is at $here. Close this window when you're done."

$types = @{ ".html" = "text/html; charset=utf-8"; ".css" = "text/css; charset=utf-8"; ".js" = "text/javascript; charset=utf-8"; ".json" = "application/json"; ".webp" = "image/webp"; ".png" = "image/png"; ".bin" = "application/octet-stream" }
while ($true) {
	$to = $listener.GetContext()
	try {
		$asked = [Uri]::UnescapeDataString($to.Request.Url.AbsolutePath)
		if ($asked.EndsWith("/")) { $asked += "index.html" }
		$file = [System.IO.Path]::GetFullPath((Join-Path $folder $asked))
		if (-not $file.StartsWith($folder + "\") -or -not [System.IO.File]::Exists($file)) {
			$to.Response.StatusCode = 404
			$file = Join-Path $folder "404.html"
		}
		$bytes = [System.IO.File]::ReadAllBytes($file)
		$type = $types[[System.IO.Path]::GetExtension($file).ToLower()]
		if ($type) { $to.Response.ContentType = $type }
		$to.Response.Headers["Cache-Control"] = "no-cache"
		$to.Response.ContentLength64 = $bytes.Length
		$to.Response.OutputStream.Write($bytes, 0, $bytes.Length)
	} catch {}
	try { $to.Response.Close() } catch {}
}
