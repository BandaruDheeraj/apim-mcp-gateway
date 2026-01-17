# Post-deploy script for APIM MCP Gateway sample
# Shows deployment outputs and next steps

param(
    [string]$EnvironmentName = $env:AZURE_ENV_NAME,
    [string]$ResourceGroup = "rg-$EnvironmentName"
)

Write-Host ""
Write-Host "═══════════════════════════════════════════════════════════════" -ForegroundColor Cyan
Write-Host "  🚀 APIM MCP Gateway Deployment Complete!" -ForegroundColor Green
Write-Host "═══════════════════════════════════════════════════════════════" -ForegroundColor Cyan
Write-Host ""

# Get APIM gateway URL
$apimGatewayUrl = $env:APIM_GATEWAY_URL
if (-not $apimGatewayUrl) {
    $apimGatewayUrl = (az apim list --resource-group $ResourceGroup --query "[0].gatewayUrl" -o tsv 2>$null)
}

# Get MCP server URL
$mcpServerUrl = $env:MCP_SERVER_URL
if (-not $mcpServerUrl) {
    $mcpServerUrl = (az containerapp show --name log-analytics-mcp --resource-group $ResourceGroup --query "properties.configuration.ingress.fqdn" -o tsv 2>$null)
    if ($mcpServerUrl) {
        $mcpServerUrl = "https://$mcpServerUrl"
    }
}

Write-Host "📍 Deployment Details:" -ForegroundColor Yellow
Write-Host ""

if ($apimGatewayUrl) {
    Write-Host "   APIM Gateway URL:" -ForegroundColor White
    Write-Host "   $apimGatewayUrl" -ForegroundColor Green
    Write-Host ""
    Write-Host "   MCP Endpoint (via APIM):" -ForegroundColor White
    Write-Host "   ${apimGatewayUrl}log-analytics/mcp/" -ForegroundColor Green
} else {
    Write-Host "   ⏳ APIM is still provisioning (takes 30-45 min)" -ForegroundColor Yellow
    Write-Host "   Run 'azd env get-values' after it completes to see the URLs" -ForegroundColor Yellow
}

Write-Host ""

if ($mcpServerUrl) {
    Write-Host "   MCP Server URL (direct):" -ForegroundColor White
    Write-Host "   $mcpServerUrl" -ForegroundColor Green
}

Write-Host ""
Write-Host "═══════════════════════════════════════════════════════════════" -ForegroundColor Cyan
Write-Host "  📋 Next Steps" -ForegroundColor Yellow
Write-Host "═══════════════════════════════════════════════════════════════" -ForegroundColor Cyan
Write-Host ""
Write-Host "1. Test the gateway (after APIM is ready):" -ForegroundColor White
Write-Host ""
Write-Host "   curl -X POST '${apimGatewayUrl}log-analytics/mcp/' \" -ForegroundColor Gray
Write-Host "     -H 'Content-Type: application/json' \" -ForegroundColor Gray
Write-Host "     -d '{\"jsonrpc\":\"2.0\",\"method\":\"tools/list\",\"id\":1}'" -ForegroundColor Gray
Write-Host ""
Write-Host "2. Configure OAuth2 (optional but recommended):" -ForegroundColor White
Write-Host ""
Write-Host "   # Create app registrations" -ForegroundColor Gray
Write-Host "   az ad app create --display-name 'MCP Gateway API'" -ForegroundColor Gray
Write-Host "   az ad app create --display-name 'SRE Agent MCP Client'" -ForegroundColor Gray
Write-Host ""
Write-Host "   # Then uncomment OAuth2 policy in APIM" -ForegroundColor Gray
Write-Host ""
Write-Host "3. Configure SRE Agent:" -ForegroundColor White
Write-Host ""
Write-Host "   Add this MCP connection in SRE Agent portal:" -ForegroundColor Gray
Write-Host "   - URL: ${apimGatewayUrl}log-analytics/mcp/" -ForegroundColor Gray
Write-Host "   - Transport: HTTP (Streamable)" -ForegroundColor Gray
Write-Host "   - Auth: OAuth2 (if configured) or API Key" -ForegroundColor Gray
Write-Host ""
Write-Host "4. Monitor in Azure Portal:" -ForegroundColor White
Write-Host ""
Write-Host "   - APIM Analytics: View request/response metrics" -ForegroundColor Gray
Write-Host "   - Application Insights: View traces and dependencies" -ForegroundColor Gray
Write-Host ""
Write-Host "5. Cleanup when done:" -ForegroundColor White
Write-Host ""
Write-Host "   azd down" -ForegroundColor Gray
Write-Host ""
Write-Host "═══════════════════════════════════════════════════════════════" -ForegroundColor Cyan
Write-Host ""
