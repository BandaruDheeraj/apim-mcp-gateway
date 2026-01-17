# Cleanup script for APIM MCP Gateway sample
# Deletes all resources created by the sample

param(
    [string]$EnvironmentName = $env:AZURE_ENV_NAME,
    [string]$ResourceGroup = "rg-$EnvironmentName",
    [switch]$Force
)

Write-Host ""
Write-Host "═══════════════════════════════════════════════════════════════" -ForegroundColor Cyan
Write-Host "  🧹 APIM MCP Gateway Cleanup" -ForegroundColor Yellow
Write-Host "═══════════════════════════════════════════════════════════════" -ForegroundColor Cyan
Write-Host ""

if (-not $EnvironmentName) {
    Write-Host "❌ Environment name not set. Please provide -EnvironmentName or set AZURE_ENV_NAME" -ForegroundColor Red
    exit 1
}

Write-Host "This will delete the following resources:" -ForegroundColor Yellow
Write-Host ""
Write-Host "  Resource Group: $ResourceGroup" -ForegroundColor White
Write-Host "  - Azure API Management" -ForegroundColor Gray
Write-Host "  - Container Apps Environment" -ForegroundColor Gray
Write-Host "  - Log Analytics MCP Server" -ForegroundColor Gray
Write-Host "  - Application Insights" -ForegroundColor Gray
Write-Host "  - Log Analytics Workspace" -ForegroundColor Gray
Write-Host "  - Managed Identity" -ForegroundColor Gray
Write-Host ""

if (-not $Force) {
    $confirmation = Read-Host "Are you sure you want to delete all resources? (yes/no)"
    if ($confirmation -ne "yes") {
        Write-Host "❌ Cleanup cancelled" -ForegroundColor Yellow
        exit 0
    }
}

Write-Host ""
Write-Host "🔄 Deleting resource group $ResourceGroup..." -ForegroundColor Cyan

# Check if resource group exists
$rgExists = az group exists --name $ResourceGroup
if ($rgExists -eq "true") {
    az group delete --name $ResourceGroup --yes --no-wait
    
    Write-Host "✅ Resource group deletion initiated (running in background)" -ForegroundColor Green
    Write-Host ""
    Write-Host "📝 Note: APIM deletion may take 10-15 minutes." -ForegroundColor Yellow
    Write-Host "   Check Azure Portal for deletion status." -ForegroundColor Yellow
} else {
    Write-Host "⚠️ Resource group $ResourceGroup does not exist" -ForegroundColor Yellow
}

# Clean up azd environment
Write-Host ""
Write-Host "🔄 Cleaning up azd environment..." -ForegroundColor Cyan

$azdEnvExists = azd env list 2>$null | Select-String -Pattern $EnvironmentName
if ($azdEnvExists) {
    # Remove environment variables
    azd env set APIM_GATEWAY_URL "" 2>$null
    azd env set MCP_SERVER_URL "" 2>$null
    
    Write-Host "✅ azd environment cleaned" -ForegroundColor Green
}

Write-Host ""
Write-Host "═══════════════════════════════════════════════════════════════" -ForegroundColor Cyan
Write-Host "  ✅ Cleanup Complete!" -ForegroundColor Green
Write-Host "═══════════════════════════════════════════════════════════════" -ForegroundColor Cyan
Write-Host ""
Write-Host "To fully remove the azd environment:" -ForegroundColor White
Write-Host "  azd env delete $EnvironmentName" -ForegroundColor Gray
Write-Host ""
