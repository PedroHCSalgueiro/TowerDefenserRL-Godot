# Resumo dos testes GUT: roda a suíte (ou parte dela) e mostra só o total, as falhas e os scripts mais lentos.
# O log completo e o gut.xml ficam em -Out (padrão: %TEMP%\gut-resumo).
#   powershell -NoProfile -File tools/test/gut.ps1                      # suíte inteira
#   powershell -NoProfile -File tools/test/gut.ps1 -Tests ilha,shop     # só tests/test_*ilha*.gd e tests/test_*shop*.gd
#   powershell -NoProfile -File tools/test/gut.ps1 -Tests shop -Name compra   # só os testes com "compra" no nome
# Código de saída: 0 se tudo passou; 1 se houve falha ou se o resumo não saiu (erro de script, travamento).
param(
	[string]$Godot = $(if ($env:GODOT) { $env:GODOT } else { 'E:\Download\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe' }),
	[string[]]$Tests = @(),
	[string]$Name = '',
	[string]$Out = (Join-Path $env:TEMP 'gut-resumo'),
	[int]$Slowest = 5
)
$ErrorActionPreference = 'Stop'
# Com -File, "-Tests a,b" chega como um texto só.
$Tests = @($Tests | ForEach-Object { $_ -split ',' } | Where-Object { $_ -ne '' })
$project = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent

if (-not (Test-Path $Godot)) {
	Write-Host "Godot não encontrado em: $Godot"
	Write-Host "Passe -Godot <caminho do console.exe> ou defina a variável GODOT."
	exit 1
}

$godotArgs = @('--headless', '--path', $project, '-s', 'addons/gut/gut_cmdln.gd', '-gexit', '-gdisable_colors')
if ($Tests.Count -gt 0) {
	$files = @()
	foreach ($t in $Tests) {
		$found = @(Get-ChildItem (Join-Path $project 'tests') -Filter "test_*$t*.gd" -File)
		if ($found.Count -eq 0) { Write-Host "Nenhum arquivo tests/test_*$t*.gd"; exit 1 }
		$files += $found | ForEach-Object { "res://tests/$($_.Name)" }
	}
	$files = @($files | Select-Object -Unique)
	$godotArgs += "-gtest=$($files -join ',')"
} else {
	$godotArgs += '-gdir=res://tests'
}
if ($Name -ne '') { $godotArgs += "-gunit_test_name=$Name" }

New-Item -ItemType Directory -Force $Out | Out-Null
$Out = (Resolve-Path $Out).Path
$xml = Join-Path $Out 'gut.xml'
$log = Join-Path $Out 'gut.log'
if (Test-Path $xml) { Remove-Item $xml -Force }
$godotArgs += "-gjunit_xml_file=$xml"

$start = Get-Date
# O Godot escreve muito em stderr (erros esperados dos testes); tudo vai para o log.
# Start-Process junta os argumentos com espaço: aspas em quem tem espaço (o caminho do projeto tem).
$quoted = $godotArgs | ForEach-Object { if ($_ -match '\s') { '"' + $_ + '"' } else { $_ } }
$p = Start-Process -FilePath $Godot -ArgumentList $quoted -NoNewWindow -Wait -PassThru `
	-RedirectStandardOutput $log -RedirectStandardError "$log.err"
$secs = [int]((Get-Date) - $start).TotalSeconds

if (-not (Test-Path $xml)) {
	Write-Host "Sem resumo do GUT (código $($p.ExitCode), $secs s). Últimas linhas do log:"
	Get-Content $log -Tail 25 -Encoding UTF8
	Get-Content "$log.err" -Tail 15 -Encoding UTF8
	Write-Host "Log completo: $log"
	exit 1
}

[xml]$doc = Get-Content $xml -Raw -Encoding UTF8
$suites = @($doc.testsuites.testsuite)
$total = [int]$doc.testsuites.tests
$fails = [int]$doc.testsuites.failures
$pending = ($suites | Measure-Object -Property skipped -Sum).Sum
Write-Host "GUT: $total testes em $($suites.Count) scripts, $fails falha(s), $pending pendente(s), $secs s."

$failed = @()
foreach ($s in $suites) {
	foreach ($c in @($s.testcase)) {
		if ($c.failure) {
			$msg = ($c.failure.InnerText -replace '\s+', ' ').Trim()
			if ($msg.Length -gt 300) { $msg = $msg.Substring(0, 300) + '...' }
			$failed += "- $($s.name) :: $($c.name)`n    $msg"
		}
	}
}
if ($failed.Count -gt 0) {
	Write-Host "`nFalhas:"
	$failed | ForEach-Object { Write-Host $_ }
	if (($failed -join ' ') -match 'golden') {
		Write-Host "`nAviso: falha ligada a golden. Não regenere tests/golden sem o aval do Pedro (ver tools/golden/README.md)."
	}
}

if ($Slowest -gt 0 -and $suites.Count -gt 1) {
	Write-Host "`nMais lentos:"
	$suites | Sort-Object { [double]$_.time } -Descending | Select-Object -First $Slowest |
		ForEach-Object { Write-Host ("  {0,6:N1} s  {1}" -f [double]$_.time, $_.name) }
}
Write-Host "`nLog completo: $log"
if ($fails -gt 0 -or $p.ExitCode -ne 0) { exit 1 }
exit 0
