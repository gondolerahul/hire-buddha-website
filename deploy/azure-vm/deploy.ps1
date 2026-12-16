<#
.SYNOPSIS
  Builds hirebuddha.com, pushes the image to the FluidBuddha registry and
  deploys it on the shared FluidBuddha VM (docs/deployment/README.md).

.DESCRIPTION
  Run from the repository root on a machine with Docker Desktop and the Azure
  CLI, signed in (`az login`) to the Pay-As-You-Go subscription:

    powershell -ExecutionPolicy Bypass -File .\deploy\azure-vm\deploy.ps1
    powershell -ExecutionPolicy Bypass -File .\deploy\azure-vm\deploy.ps1 -Edge
    powershell -ExecutionPolicy Bypass -File .\deploy\azure-vm\deploy.ps1 -Ref <old sha> -SkipBuild
    powershell -ExecutionPolicy Bypass -File .\deploy\azure-vm\deploy.ps1 -CloudBuild

  -CloudBuild builds the image in Azure instead of local Docker (use it when
  Docker Desktop isn't running). -SkipBuild needs no Docker at all.

  1. Resolves the commit (default HEAD; the working tree must be clean).
  2. Builds the image for linux/amd64 with deploy/azure-vm/build.env as build
     arguments, tagged <registry>/hirebuddha/website:<sha>, and pushes it.
  3. Through Azure Run Command (no SSH), the VM pulls the image, copies its
     /deploy folder to /opt/hirebuddha/releases/<sha>/ and runs
     hirebuddha-deploy, which rolls back by itself if the release fails.
  4. -Edge also installs hirebuddha.caddy into FluidBuddha's Caddy. Use it the
     first time (after DNS points at the VM) and whenever that file changes.
#>
[CmdletBinding()]
param(
  [string]$Ref = 'HEAD',
  [switch]$Edge,
  [switch]$SkipBuild,
  [switch]$CloudBuild,
  [switch]$AllowDirty,
  [string]$ResourceGroup = 'rg-fb-prod-core',
  [string]$VmName = 'vm-fb-prod-01',
  [string]$Registry = 'acrfbprodx47mf6'
)
$ErrorActionPreference = 'Stop'
function Step($msg) { Write-Host "`n==> $msg" -ForegroundColor Cyan }
function Invoke-Native {
  param([string]$What, [scriptblock]$Cmd)
  & $Cmd
  if ($LASTEXITCODE -ne 0) { throw "$What failed (exit $LASTEXITCODE)" }
}

$root = (git rev-parse --show-toplevel).Trim()
Set-Location $root

Step 'Resolving the commit'
$sha = (git rev-parse --verify "$Ref^{commit}").Trim()
if ($sha -notmatch '^[0-9a-f]{40}$') { throw "Not a commit: $Ref" }
if (-not $AllowDirty -and -not $SkipBuild -and (git status --porcelain)) {
  throw 'The working tree has uncommitted changes. Commit them (the image is tagged with the commit SHA) or pass -AllowDirty.'
}
$server = "$Registry.azurecr.io"
$image = "$server/hirebuddha/website:$sha"
Write-Host "Commit $sha -> $image"

if (-not $SkipBuild) {
  $buildArgs = @()
  foreach ($line in Get-Content "$root\deploy\azure-vm\build.env") {
    if ($line -match '^\s*([A-Z0-9_]+)=(.*)$') { $buildArgs += @('--build-arg', "$($Matches[1])=$($Matches[2].Trim())") }
  }
  if ($sha -ne (git rev-parse HEAD).Trim()) {
    throw "-Ref $Ref is not the checked-out commit. Check it out first, or use -SkipBuild if its image is already in the registry."
  }
  if ($CloudBuild) {
    # Builds in the registry (ACR Tasks) from the local files, minus .dockerignore. No local Docker needed.
    Step 'Building the image in Azure (ACR Tasks, linux/amd64; 3-5 minutes)'
    $env:PYTHONIOENCODING = 'utf-8'   # the build log has characters the Windows console code page can't print
    Invoke-Native 'az acr build' { az acr build --registry $Registry --image "hirebuddha/website:$sha" --platform linux/amd64 @buildArgs --build-arg "GIT_SHA=$sha" --only-show-errors . }
  } else {
    Step 'Signing in to the registry'
    Invoke-Native 'az acr login' { az acr login --name $Registry --only-show-errors }
    Step 'Building the image (linux/amd64)'
    Invoke-Native 'docker build' { docker build --platform linux/amd64 --pull @buildArgs --build-arg "GIT_SHA=$sha" -t $image . }
    Step 'Pushing the image'
    Invoke-Native 'docker push' { docker push $image }
  }
} else {
  Step 'Checking the image is in the registry'
  Invoke-Native 'az acr manifest show' { az acr manifest show-metadata --registry $Registry --name "hirebuddha/website:$sha" --query digest -o tsv --only-show-errors }
}

Step "Deploying on $VmName (Run Command; takes 1-3 minutes)"
$edgeFlag = if ($Edge) { '--edge' } else { '' }
# Plain sh, as root on the VM. Run Command returns only the last 4 KB of output;
# the full log stays in /var/log/hirebuddha/.
$remote = @'
#!/bin/sh
set -eu
SHA=__SHA__
. /etc/fluidbuddha/host.env
REL=/opt/hirebuddha/releases/$SHA
mkdir -p /opt/hirebuddha/releases /var/log/hirebuddha
az login --identity --allow-no-subscriptions --output none --only-show-errors
az acr login --name "$ACR_NAME" --output none --only-show-errors
IMG=$ACR_LOGIN_SERVER/hirebuddha/website:$SHA
docker pull --quiet "$IMG" > /dev/null
TMP=$(mktemp -d /opt/hirebuddha/releases/.fetch.XXXXXX)
CID=$(docker create "$IMG")
docker cp "$CID:/deploy/." "$TMP/"
docker rm "$CID" > /dev/null
chmod 0755 "$TMP/hirebuddha-deploy" "$TMP/hirebuddha"
rm -rf "$REL"
mv "$TMP" "$REL"
LOG=/var/log/hirebuddha/deploy-$(date +%Y%m%d-%H%M%S)-$SHA.log
RC=0
"$REL/hirebuddha-deploy" "$SHA" __EDGE__ > "$LOG" 2>&1 || RC=$?
tail -n 25 "$LOG"
echo "HB_DEPLOY_EXIT=$RC log=$LOG"
'@
$remote = $remote.Replace('__SHA__', $sha).Replace('__EDGE__', $edgeFlag).Replace("`r`n", "`n")
$scriptFile = Join-Path ([IO.Path]::GetTempPath()) "hb-deploy-$sha.sh"
[IO.File]::WriteAllText($scriptFile, $remote)
$out = az vm run-command invoke --resource-group $ResourceGroup --name $VmName --command-id RunShellScript `
  --scripts "@$scriptFile" --query 'value[0].message' -o tsv | Out-String
Remove-Item $scriptFile -ErrorAction SilentlyContinue
Write-Host $out
if ($out -notmatch 'HB_DEPLOY_EXIT=0\s') {
  throw 'The deploy failed on the VM (see the log above). A failed release rolls back to the previous one by itself.'
}

Step 'Checking the live site'
try {
  $r = Invoke-WebRequest -Uri 'https://hirebuddha.com/' -Method Head -UseBasicParsing -TimeoutSec 20
  if ($r.Headers['Content-Security-Policy'] -and -not $r.Headers['X-Powered-By']) {
    Write-Host "https://hirebuddha.com -> $($r.StatusCode), served by this deployment (CSP present)"
  } else {
    Write-Warning "https://hirebuddha.com answers $($r.StatusCode) but from the OLD server (no CSP, or X-Powered-By/Apache present). Expected until DNS points at 20.219.167.194 and the edge is set up (-Edge)."
  }
} catch {
  Write-Warning "https://hirebuddha.com is not answering from the VM yet ($($_.Exception.Message)). Expected until DNS points at 20.219.167.194 and the edge is set up (-Edge)."
}
Write-Host "`nDeployed $sha. Next: npm run smoke with BASE_URL=https://hirebuddha.com" -ForegroundColor Green
