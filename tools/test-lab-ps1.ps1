# Runs lab.ps1 against a docker stub and compares every docker call with the expected one.
# No Docker needed. Windows PowerShell 5.1 (stub: docker.exe, compiled with Add-Type) or
# pwsh on Linux (stub: sh script). Exit code 1 if any case differs.
param([string]$Lab = '', [string]$Out = '', [switch]$Require51)
$ErrorActionPreference = 'Stop'
if (-not $Lab) { $Lab = Join-Path (Split-Path $PSScriptRoot -Parent) 'lab.ps1' }
$Lab = (Resolve-Path -LiteralPath $Lab).ProviderPath
$onWindows = ($env:OS -eq 'Windows_NT')
$version = $PSVersionTable.PSVersion
if ($Require51 -and -not ($version.Major -eq 5 -and $version.Minor -eq 1)) {
  Write-Output "FAIL: Windows PowerShell 5.1 required, this is $version"; exit 1
}
$hostExe = (Get-Process -Id $PID).Path

$base = Join-Path ([IO.Path]::GetTempPath()) ('lab-ps1-' + [Guid]::NewGuid().ToString('N').Substring(0, 8))
$stubDir = Join-Path $base 'stub'
$labDir = Join-Path $base 'lab'
foreach ($d in 'stub', 'cases', 'outside', 'lab/docs', 'lab/work/6.03/context') {
  New-Item -ItemType Directory -Force -Path (Join-Path $base $d) | Out-Null
}
Copy-Item -LiteralPath $Lab -Destination (Join-Path $labDir 'lab.ps1')
foreach ($f in 'lab/README.md', 'lab/docs/GUIDE.md', 'lab/work/6.03/context/Dockerfile', 'outside/x.md') {
  Set-Content -LiteralPath (Join-Path $base $f) -Value 'x' -Encoding ASCII
}
$log = Join-Path $base 'calls.log'

# --- docker stub ---------------------------------------------------------------------------
if ($onWindows) {
  $src = @'
using System;
using System.IO;
using System.Text;
public static class DockerStub {
  static string Env(string n) { string v = Environment.GetEnvironmentVariable(n); return v == null ? "" : v; }
  public static int Main(string[] args) {
    string log = Env("STUB_LOG");
    if (log == "") { Console.Error.WriteLine("stub: STUB_LOG not set"); return 99; }
    StringBuilder sb = new StringBuilder("CALL\n");
    foreach (string a in args) sb.Append("A:").Append(a.Replace("\r", "\\r").Replace("\n", "\\n")).Append('\n');
    foreach (string n in new string[] { "LAB_UID", "LAB_GID", "LAB_TZ", "COMPOSE_FILE" })
      sb.Append("E:").Append(n).Append('=').Append(Env(n)).Append('\n');
    File.AppendAllText(log, sb.ToString(), new UTF8Encoding(false));
    string line = string.Join(" ", args);
    string match = Env("STUB_FAIL_MATCH");
    if (match != "" && line.Contains(match)) {
      string counter = log + ".fail";
      int done = File.Exists(counter) ? File.ReadAllText(counter).Length : 0;
      if (done < int.Parse(Env("STUB_FAIL_COUNT"))) {
        File.AppendAllText(counter, "x");
        if (Env("STUB_FAIL_QUIET") == "") Console.Error.WriteLine("stub: simulated failure");
        return 1;
      }
    }
    string podman = Env("STUB_PODMAN");
    if (args.Length > 0 && args[0] == "version") Console.WriteLine(podman != "" ? "Podman Engine" : "Docker Engine");
    else if (args.Length > 0 && args[0] == "info") Console.WriteLine(podman == "rootless" ? "  rootless: true" : "  rootless: false");
    else if (line.StartsWith("compose ps -a -q") && Env("STUB_NO_CONTAINERS") == "") Console.WriteLine("abc123");
    return 0;
  }
}
'@
  $stub = Join-Path $stubDir 'docker.exe'
  Add-Type -TypeDefinition $src -OutputType ConsoleApplication -OutputAssembly $stub
} else {
  $src = @'
#!/bin/sh
[ -n "$STUB_LOG" ] || { echo "stub: STUB_LOG not set" >&2; exit 99; }
{
  echo CALL
  for a in "$@"; do printf 'A:%s\n' "$a"; done
  for n in LAB_UID LAB_GID LAB_TZ COMPOSE_FILE; do eval "v=\${$n-}"; printf 'E:%s=%s\n' "$n" "$v"; done
} >> "$STUB_LOG"
line="$*"
if [ -n "${STUB_FAIL_MATCH-}" ]; then
  case "$line" in *"$STUB_FAIL_MATCH"*)
    done_=0; [ -f "$STUB_LOG.fail" ] && done_=$(wc -c < "$STUB_LOG.fail")
    if [ "$done_" -lt "$STUB_FAIL_COUNT" ]; then
      printf x >> "$STUB_LOG.fail"; [ -n "${STUB_FAIL_QUIET-}" ] || echo "stub: simulated failure" >&2; exit 1
    fi ;;
  esac
fi
case "${1-}" in
  version) if [ -n "${STUB_PODMAN-}" ]; then echo "Podman Engine"; else echo "Docker Engine"; fi ;;
  info) if [ "${STUB_PODMAN-}" = rootless ]; then echo "  rootless: true"; else echo "  rootless: false"; fi ;;
  compose) case "$line" in "compose ps -a -q"*) [ -n "${STUB_NO_CONTAINERS-}" ] || echo abc123 ;; esac ;;
esac
exit 0
'@
  $stub = Join-Path $stubDir 'docker'
  [IO.File]::WriteAllText($stub, ($src -replace "`r", '') + "`n")
  chmod +x $stub
}

# --- harness -------------------------------------------------------------------------------
$labVars = 'LAB_UID', 'LAB_GID', 'LAB_TZ', 'LAB_PODMAN', 'COMPOSE_FILE', 'LAB_EE_CONTEXT', 'LAB_EE_WORKDIR',
           'STUB_LOG', 'STUB_FAIL_MATCH', 'STUB_FAIL_COUNT', 'STUB_PODMAN', 'STUB_NO_CONTAINERS', 'STUB_FAIL_QUIET'
$saved = @{}
foreach ($n in $labVars + 'PATH') { $saved[$n] = [Environment]::GetEnvironmentVariable($n) }
$script:total = 0
$script:diffs = 0
$script:report = New-Object System.Collections.Generic.List[string]

function Say([string]$text) { $script:report.Add($text); Write-Output $text }

# one docker call as a string: [arg][arg]...
function C([string[]]$a) { '[' + ($a -join '][') + ']' }

function Read-Calls {
  $calls = New-Object System.Collections.Generic.List[string]
  $envs = New-Object System.Collections.Generic.List[hashtable]
  if (Test-Path -LiteralPath $log) {
    $current = $null
    foreach ($l in (Get-Content -LiteralPath $log -Encoding UTF8)) {
      if ($l -ceq 'CALL') {
        if ($null -ne $current) { $calls.Add($current) }
        $current = ''
        $envs.Add(@{})
      } elseif ($l.StartsWith('A:')) {
        $current += '[' + $l.Substring(2) + ']'
      } elseif ($l.StartsWith('E:')) {
        $kv = $l.Substring(2).Split([char[]]'=', 2)
        $envs[$envs.Count - 1][$kv[0]] = $kv[1]
      }
    }
    if ($null -ne $current) { $calls.Add($current) }
  }
  @{ Calls = $calls; Envs = $envs }
}

# Line: written into a script file as typed at the prompt. -AsFile: powershell -File lab.ps1 <Line>.
function Case {
  param([string]$Name, [string]$Line = '', [string[]]$Calls = @(), [int]$Rc = 0, [hashtable]$Vars = @{},
        [string]$Cwd = 'lab', [string]$Text = '', [hashtable]$SeenEnv = @{}, [switch]$AsFile,
        [switch]$ShowTz)
  $script:total++
  foreach ($n in $labVars) { [Environment]::SetEnvironmentVariable($n, $null) }
  $env:STUB_LOG = $log
  $env:LAB_PODMAN = '0'
  $env:LAB_TZ = 'Etc/Test'
  foreach ($k in $Vars.Keys) { [Environment]::SetEnvironmentVariable($k, $Vars[$k]) }
  Remove-Item -LiteralPath $log, "$log.fail" -ErrorAction SilentlyContinue

  $target = Join-Path $labDir 'lab.ps1'
  $dir = Join-Path $base $Cwd
  if ($AsFile) {
    $arguments = "-NoProfile -ExecutionPolicy Bypass -File `"$target`" $Line"
  } else {
    $case = Join-Path $base "cases/case$($script:total).ps1"
    $quoted = $target.Replace("'", "''")
    $body = @(
      '$global:LASTEXITCODE = 0'
      "try { & '$quoted' $Line } catch { Write-Output `"EXCEPTION: `$(`$_.Exception.Message)`"; exit 98 }"
      'exit $LASTEXITCODE'
    )
    Set-Content -LiteralPath $case -Value $body -Encoding ASCII
    $arguments = "-NoProfile -ExecutionPolicy Bypass -File `"$case`""
  }
  $psi = New-Object System.Diagnostics.ProcessStartInfo
  $psi.FileName = $hostExe
  $psi.Arguments = $arguments
  $psi.WorkingDirectory = $dir
  $psi.UseShellExecute = $false
  $psi.RedirectStandardInput = $true
  $psi.RedirectStandardOutput = $true
  $psi.RedirectStandardError = $true
  $p = [System.Diagnostics.Process]::Start($psi)
  $p.StandardInput.Close()
  $stdout = $p.StandardOutput.ReadToEndAsync()
  $stderr = $p.StandardError.ReadToEndAsync()
  if (-not $p.WaitForExit(120000)) { $p.Kill(); $p.WaitForExit() }
  $output = $stdout.Result + $stderr.Result
  $seen = Read-Calls

  $why = @()
  $want = $Calls -join "`n"
  $got = $seen.Calls.ToArray() -join "`n"
  if ($want -cne $got) { $why += 'calls' }
  if ($p.ExitCode -ne $Rc) { $why += "exit code $($p.ExitCode), expected $Rc" }
  if ($Text -and $output -notmatch $Text) { $why += "output lacks '$Text'" }
  foreach ($k in $SeenEnv.Keys) {
    $value = '<no call>'
    if ($seen.Envs.Count) { $value = $seen.Envs[$seen.Envs.Count - 1][$k] }
    if ($value -cne $SeenEnv[$k]) { $why += "$k='$value', expected '$($SeenEnv[$k])'" }
  }
  if ($ShowTz -and $seen.Envs.Count) {
    Say "info  host zone '$([TimeZoneInfo]::Local.Id)' -> LAB_TZ='$($seen.Envs[0]['LAB_TZ'])'"
  }
  if (-not $why.Count) { Say "ok    $Name"; return }
  $script:diffs++
  Say "DIFF  ${Name}: $($why -join '; ')"
  Say "        line:     $Line"
  if ($want -cne $got) {
    foreach ($c in $Calls) { Say "        expected: $c" }
    if (-not $Calls.Count) { Say '        expected: (no docker call)' }
    foreach ($c in $seen.Calls) { Say "        got:      $c" }
    if (-not $seen.Calls.Count) { Say '        got:      (no docker call)' }
  }
  foreach ($l in (($output -split "`r?`n") | Where-Object { $_.Trim() } | Select-Object -First 4)) {
    Say "        output:   $l"
  }
}

# --- expected calls ------------------------------------------------------------------------
$exec = 'compose', 'exec', '-u', 'learner', 'control'
$execT = 'compose', 'exec', '-T', '-u', 'learner', 'control'
$fwd = $exec + 'lab'
$raw = C ($execT + 'ansible', 'targets', '-m', 'ansible.builtin.raw', '-a', 'true')
$status = C ($execT + 'lab', 'status')
$writable = C ($execT + 'sh', '-c', 'test -w /lab/work && test -w /lab/.lab')
$up = C ('compose', 'up', '-d', '--build')
$psq = C ('compose', 'ps', '-a', '-q', 'control')
$recreate = 'compose', 'up', '-d', '--force-recreate', '--no-deps'
$build = C ('compose', '--profile', 'ee', 'build', 'ee')
$run = 'compose', 'run', '--rm', '-w'
$sep = [string][IO.Path]::PathSeparator
$override = 'compose.yaml' + $sep + 'compose.podman.yaml'

try {
  $env:PATH = $stubDir + $sep + $env:PATH
  # never go on unless 'docker' is the stub: some cases run 'down' and 'destroy'
  $found = (Get-Command docker -CommandType Application | Select-Object -First 1).Path
  if ($found -ine $stub) { Say "FAIL: docker resolves to $found, not to the stub"; exit 1 }
  Say "PowerShell $version, windows=$onWindows, lab.ps1: $Lab"

  Say '--- arguments'
  Case 'plain'               'check 1.03'               @(C ($fwd + 'check', '1.03'))
  Case 'solve -y'            'solve 1.03 -y'            @(C ($fwd + 'solve', '1.03', '-y'))
  Case '-v'                  'check 1.03 -v'            @(C ($fwd + 'check', '1.03', '-v'))
  Case '-vv'                 'check 1.03 -vv'           @(C ($fwd + 'check', '1.03', '-vv'))
  Case "'-v' quoted"         "check 1.03 '-v'"          @(C ($fwd + 'check', '1.03', '-v'))
  Case '-e k=v'              'check 1.03 -e x=1'        @(C ($fwd + 'check', '1.03', '-e', 'x=1'))
  Case '-l'                  'check 1.03 -l debian'     @(C ($fwd + 'check', '1.03', '-l', 'debian'))
  Case '-i'                  'check 1.03 -i inv.ini'    @(C ($fwd + 'check', '1.03', '-i', 'inv.ini'))
  Case '-f'                  'check 1.03 -f 1'          @(C ($fwd + 'check', '1.03', '-f', '1'))
  Case '-C -D'               'check 1.03 -C -D'         @(C ($fwd + 'check', '1.03', '-C', '-D'))
  Case '--check --diff'      'check 1.03 --check --diff' @(C ($fwd + 'check', '1.03', '--check', '--diff'))
  # PowerShell itself consumes a bare -- before lab.ps1 sees it; quoted it is an ordinary argument
  Case '-- (consumed)'       'check 1.03 -- -v'         @(C ($fwd + 'check', '1.03', '-v'))
  Case "'--' quoted"         "check 1.03 '--' -v"       @(C ($fwd + 'check', '1.03', '--', '-v'))

  Case '-d'                  'check 1.03 -d'            @(C ($fwd + 'check', '1.03', '-d'))
  Case '-c'                  'check 1.03 -c local'      @(C ($fwd + 'check', '1.03', '-c', 'local'))
  Case 'id with trailing 0'  'check 4.10'               @(C ($fwd + 'check', '4.10'))
  Case 'leading 0'           'lesson 05'                @(C ($fwd + 'lesson', '05'))

  Say '--- quoting'
  Case 'space'               "show 'a b'"               @(C ($fwd + 'show', 'a b'))
  Case 'comma unquoted'      'check 1.03 --tags a,b'    @(C ($fwd + 'check', '1.03', '--tags', 'a,b'))
  Case 'comma quoted'        "check 1.03 --tags 'a,b'"  @(C ($fwd + 'check', '1.03', '--tags', 'a,b'))
  Case 'JSON with quotes'    'check 1.03 -e ''{"a": 1}''' @(C ($fwd + 'check', '1.03', '-e', '{"a": 1}'))
  Case 'JSON, space in value' 'check 1.03 -e ''{"a b": "x y"}''' @(C ($fwd + 'check', '1.03', '-e', '{"a b": "x y"}'))
  Case 'empty string'        "check 1.03 ''"            @(C ($fwd + 'check', '1.03', ''))
  $msg = "msg={{ '10.1.2.0/24' | ansible.utils.ipaddr('size') }}"
  Case 'ee run: L20 line'    "ee run ansible localhost -m ansible.builtin.debug -a `"$msg`"" `
    @(C ($run + '/lab', 'ee', 'ansible', 'localhost', '-m', 'ansible.builtin.debug', '-a', $msg))
  Case 'ee run: -e -v'       'ee run ansible-playbook site.yml -e x=1 -v' `
    @(C ($run + '/lab', 'ee', 'ansible-playbook', 'site.yml', '-e', 'x=1', '-v'))
  Case 'ee run: --version'   'ee run ansible --version' @(C ($run + '/lab', 'ee', 'ansible', '--version'))
  Case 'logs -f'             'logs -f'                  @(C ('compose', 'logs', '-f'))
  Case 'logs -f svc'         'logs -f control'          @(C ('compose', 'logs', '-f', 'control'))
  Case 'logs --tail'         'logs --tail 5 control'    @(C ('compose', 'logs', '--tail', '5', 'control'))

  Say '--- commands'
  Case 'no argument'         ''                         @(C ($fwd + 'help'))
  Case 'up'                  'up'                       @($up, $raw, $status, $writable)
  Case 'up: targets not ready yet (stderr)' 'up'        @($up, $raw, $raw, $raw, $status, $writable) `
    -Vars @{ STUB_FAIL_MATCH = 'builtin.raw'; STUB_FAIL_COUNT = '2' }
  Case 'up: not writable'    'up'                       @($up, $raw, $status, $writable) -Text 'WARNING' `
    -Vars @{ STUB_FAIL_MATCH = 'test -w'; STUB_FAIL_COUNT = '1'; STUB_FAIL_QUIET = '1' }
  Case 'pause'               'pause'                    @(C ('compose', 'stop'))
  Case 'resume'              'resume'                   @($psq, (C ('compose', 'start')), $raw, $status, $writable)
  Case 'resume: nothing'     'resume'                   @($psq) -Rc 1 -Text 'Nothing to resume' `
    -Vars @{ STUB_NO_CONTAINERS = '1' }
  Case 'down'                'down'                     @(C ('compose', 'down'))
  Case 'destroy'             'destroy'                  @(C ('compose', 'down', '-v', '--rmi', 'local'))
  Case 'reset one'           'reset debian'             @(C ($recreate + 'debian'))
  Case 'reset two'           'reset debian rocky'       @(C ($recreate + 'debian', 'rocky'))
  Case 'reset all'           'reset all' `
    @(C ($recreate + 'debian', 'ubuntu', 'rocky', 'alma', 'fedora', 'opensuse', 'arch', 'alpine'))
  Case 'reset: no host'      'reset'                    @() -Rc 1 -Text 'usage'
  Case 'shell'               'shell'                    @(C ($exec + 'bash'))
  Case 'ps'                  'ps'                       @(C ('compose', 'ps'))

  Case 'up: compose fails'   'up'                       @($up) -Rc 1 `
    -Vars @{ STUB_FAIL_MATCH = 'up -d --build'; STUB_FAIL_COUNT = '1' }
  Case 'down: compose fails' 'down'                     @(C ('compose', 'down')) -Rc 1 `
    -Vars @{ STUB_FAIL_MATCH = 'compose down'; STUB_FAIL_COUNT = '1' }

  Say '--- view'
  $view = 'compose', 'exec', '-u', 'learner', '-w', '/lab', 'control', 'lab-view'
  Case 'view'                'view README.md'           @(C ($view + '/lab/README.md'))
  Case 'view from subdir'    'view GUIDE.md'            @(C ($view + '/lab/docs/GUIDE.md')) -Cwd 'lab/docs'
  Case 'view outside'        'view x.md'                @() -Rc 1 -Cwd 'outside' -Text 'only files inside'
  Case 'view missing'        'view nope.md'             @() -Rc 1 -Text 'file not found'
  Case 'view: no file'       'view'                     @() -Rc 1 -Text 'usage'

  Say '--- ee'
  Case 'ee build'            'ee build'                 @($build)
  Case 'ee build: 2nd try'   'ee build'                 @($build, $build) -Text 'trying again' `
    -Vars @{ STUB_FAIL_MATCH = 'build ee'; STUB_FAIL_COUNT = '1' }
  Case 'ee build: gives up'  'ee build'                 @($build, $build, $build) -Rc 1 `
    -Vars @{ STUB_FAIL_MATCH = 'build ee'; STUB_FAIL_COUNT = '3' }
  Case 'ee build: no context' 'ee build'                @() -Rc 1 -Text 'Dockerfile' `
    -Vars @{ LAB_EE_CONTEXT = './nope' }
  Case 'ee run from subdir'  'ee run ansible'           @(C ($run + '/lab/work/6.03', 'ee', 'ansible')) -Cwd 'lab/work/6.03'
  Case 'ee run LAB_EE_WORKDIR' 'ee run ansible'         @(C ($run + '/x', 'ee', 'ansible')) -Vars @{ LAB_EE_WORKDIR = '/x' }
  Case 'ee run outside'      'ee run ansible'           @() -Rc 1 -Cwd 'outside' -Text 'inside the lab'
  Case 'ee run: no command'  'ee run'                   @() -Rc 1 -Text 'usage'
  Case 'ee: unknown'         'ee nope'                  @() -Rc 1 -Text 'usage'

  Say '--- caller session'
  $again = "ee run ansible; & '" + (Join-Path $labDir 'lab.ps1').Replace("'", "''") + "' ee run ansible"
  $sub = C ($run + '/lab/work/6.03', 'ee', 'ansible')
  Case 'ee run twice from subdir' $again                @($sub, $sub) -Cwd 'lab/work/6.03'
  $after = "ee run; & '" + (Join-Path $labDir 'lab.ps1').Replace("'", "''") + "' ee run ansible"
  Case 'location kept after exit' $after                @($sub) -Cwd 'lab/work/6.03'
  Case '-v -e with -File'    'check 1.03 -v -e x=1'     @(C ($fwd + 'check', '1.03', '-v', '-e', 'x=1')) -AsFile
  Case 'exit code with -File' 'check 1.03'              @(C ($fwd + 'check', '1.03')) -Rc 1 -AsFile `
    -Vars @{ STUB_FAIL_MATCH = 'lab check'; STUB_FAIL_COUNT = '1' }

  Say '--- environment'
  $ps = C ('compose', 'ps')
  Case 'defaults'            'ps'                       @($ps) -SeenEnv @{ LAB_UID = '1000'; LAB_GID = '1000' }
  Case 'LAB_TZ kept'         'ps'                       @($ps) -SeenEnv @{ LAB_TZ = 'Etc/Test' }
  Case 'LAB_TZ detected'     'ps'                       @($ps) -Vars @{ LAB_TZ = $null } -ShowTz
  $ver = C @('version')
  Case 'Docker'              'ps'                       @($ver, $ps) -Vars @{ LAB_PODMAN = $null } `
    -SeenEnv @{ COMPOSE_FILE = '' }
  Case 'Podman rootless'     'ps'                       @($ver, (C @('info')), $ps) `
    -Vars @{ LAB_PODMAN = $null; STUB_PODMAN = 'rootless' } -SeenEnv @{ COMPOSE_FILE = $override }
  Case 'Podman rootful'      'ps'                       @($ver, (C @('info')), $ps) `
    -Vars @{ LAB_PODMAN = $null; STUB_PODMAN = 'rootful' } -SeenEnv @{ COMPOSE_FILE = '' }
  Case 'LAB_PODMAN=1'        'ps'                       @($ps) -Vars @{ LAB_PODMAN = '1' } `
    -SeenEnv @{ COMPOSE_FILE = $override }
  Case 'own COMPOSE_FILE'    'ps'                       @($ps) -Vars @{ LAB_PODMAN = '1'; COMPOSE_FILE = 'my.yaml' } `
    -SeenEnv @{ COMPOSE_FILE = 'my.yaml' }

  Say "=== $($script:total) cases, $($script:diffs) DIFF"
} finally {
  foreach ($n in $saved.Keys) { [Environment]::SetEnvironmentVariable($n, $saved[$n]) }
  if ($Out) { [IO.File]::WriteAllLines($Out, [string[]]$script:report.ToArray()) }
  Remove-Item -LiteralPath $base -Recurse -Force -ErrorAction SilentlyContinue
}
if ($script:diffs) { exit 1 }
exit 0
