# Builds the signed release bundle for Google Play: build\GlassRush-release.aab
# The first run creates your release key. The password is asked for each time and never saved.
param(
	[string]$Key = "D:\Android\keys\glassrush-release.keystore",
	[string]$Out = "build\GlassRush-release.aab"
)
$ErrorActionPreference = "Stop"
$alias = "glassrush"
$env:JAVA_HOME = "D:\Android\jdk17\jdk-17.0.21.1+2"
$keytool = "$env:JAVA_HOME\bin\keytool.exe"
$godot = "D:\Android\godot\Godot_v4.8-stable_win64_console.exe"
Set-Location (Split-Path $PSScriptRoot -Parent)

function Read-Secret([string]$Prompt) {
	(New-Object System.Net.NetworkCredential("", (Read-Host $Prompt -AsSecureString))).Password
}

$isNew = -not (Test-Path $Key)
$ownPassword = -not $env:GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD
try {
	if ($ownPassword) {
		if ($isNew) { Write-Host "Choose a password for your new release key (6 or more letters/numbers)." }
		$pw = Read-Secret "Release key password"
		if ($pw -notmatch '^[A-Za-z0-9]{6,}$') { throw "Use 6 or more letters and numbers only." }
		if ($isNew -and $pw -cne (Read-Secret "Type it again")) { throw "The two passwords do not match." }
		$env:GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD = $pw
	}
	if ($isNew) {
		& $keytool -genkeypair -keystore $Key -alias $alias -keyalg RSA -keysize 4096 -validity 10950 -storetype PKCS12 -dname "CN=Glass Rush" -storepass:env GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD
		if ($LASTEXITCODE -ne 0) { throw "The key could not be created." }
		Write-Host "Key created: $Key  -  back up this file and its password."
	} else {
		& $keytool -list -keystore $Key -alias $alias -storepass:env GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD | Out-Null
		if ($LASTEXITCODE -ne 0) { throw "Wrong password for $Key" }
	}
	$env:GODOT_ANDROID_KEYSTORE_RELEASE_PATH = $Key
	$env:GODOT_ANDROID_KEYSTORE_RELEASE_USER = $alias
	$start = Get-Date
	& $godot --headless --path . --export-release "Android Play" $Out
	if ($LASTEXITCODE -ne 0 -or -not (Test-Path $Out) -or (Get-Item $Out).LastWriteTime -lt $start) { throw "The build failed. See the messages above." }
	Write-Host ("DONE: {0}  ({1:N0} MB)" -f (Resolve-Path $Out), ((Get-Item $Out).Length / 1MB))
} finally {
	if ($ownPassword) { Remove-Item Env:GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD -ErrorAction SilentlyContinue }
}
