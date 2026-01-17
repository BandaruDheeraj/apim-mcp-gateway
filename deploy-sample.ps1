# Deploy script for APIM MCP Gateway sample
# Deploys the complete environment using Azure Developer CLI

param(
    [string]$EnvironmentName = "apim-mcp-demo",
    [string]$Location = "eastus",
    [ValidateSet("Developer", "Basic", "Standard", "Premium")]
    [string]$ApimSku = "Developer"
)

Write-Host ""
Write-Host "═══════════════════════════════════════════════════════════════" -ForegroundColor Cyan
Write-Host "  🚀 APIM MCP Gateway Deployment" -ForegroundColor Green
Write-Host "═══════════════════════════════════════════════════════════════" -ForegroundColor Cyan
Write-Host ""

Write-Host "📋 Configuration:" -ForegroundColor Yellow
Write-Host "   Environment: $EnvironmentName" -ForegroundColor White
Write-Host "   Location: $Location" -ForegroundColor White
Write-Host "   APIM SKU: $ApimSku" -ForegroundColor White
Write-Host ""

# Check prerequisites
Write-Host "🔍 Checking prerequisites..." -ForegroundColor Cyan

# Check Azure CLI
$azVersion = az version --output json 2>$null | ConvertFrom-Json
if (-not $azVersion) {
    Write-Host "❌ Azure CLI not found. Please install: https://aka.ms/installazurecli" -ForegroundColor Red
    exit 1
}
Write-Host "   ✅ Azure CLI: $($azVersion.'azure-cli')" -ForegroundColor Green

# Check azd
$azdVersion = azd version 2>$null
if (-not $azdVersion) {
    Write-Host "❌ Azure Developer CLI (azd) not found. Please install: https://aka.ms/install-azd" -ForegroundColor Red
    exit 1
}
Write-Host "   ✅ Azure Developer CLI: $azdVersion" -ForegroundColor Green

# Check login status
$account = az account show 2>$null | ConvertFrom-Json
if (-not $account) {
    Write-Host "❌ Not logged in to Azure. Please run: az login" -ForegroundColor Red
    exit 1
}
Write-Host "   ✅ Logged in as: $($account.user.name)" -ForegroundColor Green
Write-Host "   ✅ Subscription: $($account.name)" -ForegroundColor Green

Write-Host ""
Write-Host "⚠️ Important Notes:" -ForegroundColor Yellow
Write-Host "   - APIM provisioning takes 30-45 minutes" -ForegroundColor White
Write-Host "   - Developer tier costs ~\$50/month" -ForegroundColor White
Write-Host "   - Run 'azd down' when done to avoid charges" -ForegroundColor White
Write-Host ""

$confirmation = Read-Host "Continue with deployment? (yes/no)"
if ($confirmation -ne "yes") {
    Write-Host "❌ Deployment cancelled" -ForegroundColor Yellow
    exit 0
}

Write-Host ""
Write-Host "🔄 Initializing azd environment..." -ForegroundColor Cyan

# Initialize azd environment
azd env new $EnvironmentName 2>$null
azd env select $EnvironmentName

# Set environment variables
azd env set AZURE_LOCATION $Location
azd env set apimSku $ApimSku

Write-Host ""
Write-Host "🔄 Starting deployment with azd up..." -ForegroundColor Cyan
Write-Host "   This will take 30-45 minutes for APIM provisioning." -ForegroundColor Yellow
Write-Host ""

# Run azd up
azd up --no-prompt

if ($LASTEXITCODE -eq 0) {
    Write-Host ""
    Write-Host "═══════════════════════════════════════════════════════════════" -ForegroundColor Cyan
    Write-Host "  ✅ Deployment Successful!" -ForegroundColor Green
    Write-Host "═══════════════════════════════════════════════════════════════" -ForegroundColor Cyan
} else {
    Write-Host ""
    Write-Host "═══════════════════════════════════════════════════════════════" -ForegroundColor Cyan
    Write-Host "  ❌ Deployment Failed" -ForegroundColor Red
    Write-Host "═══════════════════════════════════════════════════════════════" -ForegroundColor Cyan
    Write-Host ""
    Write-Host "Check the error messages above and try again." -ForegroundColor Yellow
    Write-Host "You can also check the Azure Portal for more details." -ForegroundColor Yellow
    exit 1
}
