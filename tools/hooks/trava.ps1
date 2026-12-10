# Trava do Claude Code (hook PreToolUse em .claude/settings.json).
# Pede o clique do Pedro antes de:
#   - qualquer ferramenta do PixelLab que não seja só leitura (gasta crédito ou apaga arte);
#   - qualquer escrita no Notion;
#   - git commit e git push (Bash ou PowerShell).
# O que for só leitura passa direto. Ferramenta nova e desconhecida cai no pedido de clique.
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = New-Object System.Text.UTF8Encoding $false
$data = [Console]::In.ReadToEnd() | ConvertFrom-Json
$tool = [string]$data.tool_name
$reason = $null

if ($tool -like 'mcp__pixellab__*') {
	$name = $tool.Substring('mcp__pixellab__'.Length)
	$free = '^(get_|list_|search_|wait_for_jobs$|pixelart_workbench$|vfx_workbench$|agent_inspect$|agent_list$)'
	if ($name -like 'delete_*') {
		$reason = "PixelLab: '$name' APAGA arte paga sem volta. Só com o sim do Pedro."
	} elseif ($name -notmatch $free) {
		$reason = "PixelLab: '$name' pode gastar crédito. Confira custo e saldo antes."
	}
} elseif ($tool -like 'mcp__notion__*') {
	$name = $tool.Substring('mcp__notion__'.Length)
	$read = '^notion-(fetch|search|get-|list-|query-|view-version|memory-search|download-|read-session-event|wait-session)'
	if ($name -notmatch $read) {
		$reason = "Notion: '$name' grava no Notion. Só com o sim do Pedro."
	}
} elseif ($tool -eq 'Bash' -or $tool -eq 'PowerShell') {
	$cmd = [string]$data.tool_input.command
	# Pega também "git -C pasta commit" e comandos encadeados; na dúvida, pede o clique.
	if ($cmd -match '\bgit\b[^|;&\r\n]*?\s(commit|push)\b') {
		$reason = "git $($Matches[1]): só com pedido do Pedro."
	}
}

if ($reason) {
	$decision = 'ask'
	# Nos modos sem janela de clique (bypass, auto, dontAsk) o "ask" não segura: aí a trava nega,
	# a não ser que exista o arquivo de liberação, que vale uma ação só e é apagado aqui.
	if (@('default', 'acceptEdits', 'plan') -notcontains [string]$data.permission_mode) {
		$flag = Join-Path ([string]$data.cwd) '.claude\trava-liberada'
		if (Test-Path $flag) {
			Remove-Item $flag -Force
			exit 0
		}
		$decision = 'deny'
		$reason += ' Pergunte ao Pedro no chat. Só se ele disser sim, crie o arquivo .claude/trava-liberada (vale uma ação) e tente de novo.'
	}
	@{ hookSpecificOutput = @{
		hookEventName = 'PreToolUse'
		permissionDecision = $decision
		permissionDecisionReason = $reason
	} } | ConvertTo-Json -Compress -Depth 4
}
exit 0
