# Host-side wrapper for Windows (PowerShell 7+ / Windows PowerShell 5.1)
# Lifecycle via docker compose, everything else is forwarded to 'lab' in the control node.
# No param() block: a [Parameter()] attribute makes a script "advanced", and PowerShell then takes
# -v, -e, -i, -c ... for its own parameters instead of passing them on.
$Command = 'help'
$Rest = @()
if ($args.Count -gt 0) { $Command = $args[0] }
if ($args.Count -gt 1) { $Rest = @($args[1..($args.Count - 1)]) }
# Only arguments that need it are touched, so that e.g. the exercise id 4.10 stays as typed.
for ($i = 0; $i -lt $Rest.Count; $i++) {
  if ($Rest[$i] -is [array]) { $Rest[$i] = $Rest[$i] -join ',' }   # unquoted a,b is an array
  # Windows PowerShell 5.1 (and pwsh < 7.3) drops empty strings and inner quotes on the way to docker
  if ($Rest[$i] -is [string] -and $PSVersionTable.PSVersion -lt [version]'7.3') {
    if ($Rest[$i] -eq '') { $Rest[$i] = '""' }
    elseif ($Rest[$i].Contains('"')) {
      $quoted = $Rest[$i] -replace '(\\*)"', '$1$1\"'
      if ($quoted -match '\s') { $quoted = $quoted -replace '(\\+)$', '$1$1' }
      $Rest[$i] = $quoted
    }
  }
}
$ErrorActionPreference = 'Stop'
$CallerPwd = (Get-Location -PSProvider FileSystem).ProviderPath
if (-not $env:LAB_UID) { $env:LAB_UID = '1000' }
if (-not $env:LAB_TZ) {
  $iana = $null
  try {
    $win = [System.TimeZoneInfo]::Local.Id
    if ($win -match '/') { $iana = $win }                      # already IANA (PowerShell on Linux/macOS)
    elseif ([System.TimeZoneInfo]::TryConvertWindowsIdToIanaId($win, [ref]$iana)) { }
  } catch { }                                                  # Windows PowerShell 5.1: no conversion API
  $env:LAB_TZ = if ($iana) { $iana } else { 'UTC' }
}
if (-not $env:LAB_GID) { $env:LAB_GID = '1000' }
# Rootless Podman (issue #63): add compose.podman.yaml (userns keep-id), unless COMPOSE_FILE is
# set already. LAB_PODMAN=1 forces the override, LAB_PODMAN=0 switches it off.
if (-not $env:COMPOSE_FILE) {
  $usePodman = switch ($env:LAB_PODMAN) {
    '1' { $true }
    '0' { $false }
    default {
      & {
        $ErrorActionPreference = 'Continue'   # stderr of a native command must not stop the script
        try {
          $ver = (docker version 2>$null | Out-String)
          if ($ver -notmatch '(?i)podman') { return $false }
          (docker info 2>$null | Out-String) -match '(?im)^\s*(rootless: true|rootless|name=rootless)\s*$'
        } catch { $false }
      }
    }
  }
  if ($usePodman) { $env:COMPOSE_FILE = 'compose.yaml' + [IO.Path]::PathSeparator + 'compose.podman.yaml' }
}
$Targets = 'debian','ubuntu','rocky','alma','fedora','opensuse','arch','alpine'

function Wait-Ready {
  Write-Host 'Waiting for targets to accept SSH ...'
  for ($i = 0; $i -lt 60; $i++) {
    # EAP Continue: with Stop, 5.1 ends the script as soon as docker writes to a redirected stderr
    & { $ErrorActionPreference = 'Continue'; docker compose exec -T -u learner control ansible targets -m ansible.builtin.raw -a true *> $null }
    if ($LASTEXITCODE -eq 0) { break }
    Start-Sleep -Seconds 3
  }
  docker compose exec -T -u learner control lab status
  # ./work and ./.lab must be writable for learner in the control node
  & { $ErrorActionPreference = 'Continue'; docker compose exec -T -u learner control sh -c 'test -w /lab/work && test -w /lab/.lab' *> $null }
  if ($LASTEXITCODE -ne 0) {
    Write-Host "`nWARNING: ./work or ./.lab is not writable for learner in the control node"
    Write-Host '         progress or work files will not be saved - see docs/TROUBLESHOOTING.md'
    Write-Host '         (rootless Podman: INSTALL.md, section Podman)'
  }
}

# the location is restored at the end: a script shares it with the shell that called it
Push-Location -LiteralPath $PSScriptRoot
try {
switch ($Command) {
  'up' {
    if ($env:COMPOSE_FILE -like '*compose.podman.yaml*') { Write-Host 'rootless Podman: using compose.podman.yaml (userns keep-id)' }
    docker compose up -d --build
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
    Wait-Ready
    Write-Host "`nReady. Next: .\lab.ps1 shell   then   lab placement   or   lab show 0.01"
    $global:LASTEXITCODE = 0
  }
  # pause/resume keep the containers (and every change made to the targets);
  # down removes them - the next up starts all targets fresh (Python on alpine: lab solve 0.02 -y)
  'pause'   { docker compose stop }
  'resume' {
    # after 'down' there is nothing to start - say so instead of docker's "no container" error
    $paused = & {
      $ErrorActionPreference = 'Continue'   # stderr of a native command must not stop the script
      try { (docker compose ps -a -q control 2>$null | Out-String).Trim() } catch { '' }
    }
    if (-not $paused) {
      Write-Host 'Nothing to resume: there is no paused lab (.\lab.ps1 down removes the containers).'
      Write-Host 'Start a new lab with .\lab.ps1 up - the targets start fresh.'
      exit 1
    }
    docker compose start
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
    Wait-Ready
    Write-Host "`nResumed with the state of the last pause. Next: .\lab.ps1 shell"
    $global:LASTEXITCODE = 0
  }
  'down'    { docker compose down }
  'destroy' { docker compose down -v --rmi local }
  'reset' {
    if (-not $Rest) { Write-Host 'usage: .\lab.ps1 reset <host...|all>'; exit 1 }
    # @(): without it a single host becomes a string, and splatting passes it letter by letter
    $hosts = @(if ($Rest[0] -eq 'all') { $Targets } else { $Rest })
    docker compose up -d --force-recreate --no-deps @hosts
  }
  'shell' { docker compose exec -u learner control bash }
  'view' {
    if (-not $Rest -or $Rest.Count -ne 1) { Write-Host 'usage: .\lab.ps1 view <file.md>'; exit 1 }
    # relative paths are resolved against the caller's location
    $full = (Resolve-Path -LiteralPath (Join-Path $CallerPwd $Rest[0]) -ErrorAction SilentlyContinue)
    if (-not $full) { $full = Resolve-Path -LiteralPath $Rest[0] -ErrorAction SilentlyContinue }
    if (-not $full) { Write-Host "file not found: $($Rest[0])"; exit 1 }
    $full = $full.ProviderPath
    $root = (Resolve-Path -LiteralPath $PSScriptRoot).ProviderPath.TrimEnd('\', '/')
    if (-not $full.StartsWith($root + [IO.Path]::DirectorySeparatorChar, [StringComparison]::OrdinalIgnoreCase)) {
      Write-Host "only files inside the lab ($root) can be shown"; exit 1
    }
    $rel = $full.Substring($root.Length + 1) -replace '\\', '/'
    docker compose exec -u learner -w /lab control lab-view "/lab/$rel"
  }
  # exercise 6.03: the execution environment is built and run by Docker on the host
  'ee' {
    $sub = if ($Rest) { $Rest[0] } else { '' }
    switch ($sub) {
      'build' {
        $ctx = if ($env:LAB_EE_CONTEXT) { $env:LAB_EE_CONTEXT } else { './work/6.03/context' }
        if (-not (Test-Path -LiteralPath (Join-Path $ctx 'Dockerfile'))) {
          Write-Host "no $ctx/Dockerfile - run 'ansible-builder create' in the control node first (lab show 6.03)"; exit 1
        }
        # a Galaxy download sometimes ends with 'Connection reset by peer': the layer cache keeps
        # the finished steps, so a second attempt is cheap
        for ($a = 1; $a -le 3; $a++) {
          docker compose --profile ee build ee
          if ($LASTEXITCODE -eq 0) { break }
          if ($a -eq 3) { exit 1 }
          Write-Host "build attempt $a failed - trying again ($($a + 1) of 3)"
        }
      }
      'run' {
        $cmd = @($Rest | Select-Object -Skip 1)
        if ($cmd.Count -eq 0) { Write-Host 'usage: .\lab.ps1 ee run <command...>   e.g. ansible-playbook site.yml'; exit 1 }
        $wd = $env:LAB_EE_WORKDIR
        if (-not $wd) {
          $root = (Resolve-Path -LiteralPath $PSScriptRoot).ProviderPath.TrimEnd('\', '/')
          $here = $CallerPwd.TrimEnd('\', '/')
          if ($here -ieq $root) { $wd = '/lab' }
          elseif ($here.StartsWith($root + [IO.Path]::DirectorySeparatorChar, [StringComparison]::OrdinalIgnoreCase)) {
            $wd = '/lab/' + ($here.Substring($root.Length + 1) -replace '\\', '/')
          } else { Write-Host "run it from a directory inside the lab ($root), e.g. work\6.03"; exit 1 }
        }
        docker compose run --rm -w $wd ee @cmd
      }
      default { Write-Host 'usage: .\lab.ps1 ee build | .\lab.ps1 ee run <command...>'; exit 1 }
    }
  }
  'ps'    { docker compose ps }
  'logs'  { docker compose logs @Rest }
  default { docker compose exec -u learner control lab $Command @Rest }
}
} finally {
  Pop-Location
}
exit $LASTEXITCODE   # pass on docker's exit code, as lab.sh does
