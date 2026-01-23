# Deploy script for APIM MCP Gateway sample
# Deploys the complete environment using Azure Developer CLI

param(
    [string]$EnvironmentName = "apim-mcp-demo",
    [string]$Location = "eastus2",
    [ValidateSet("Developer", "Basic", "Standard", "Premium")]
    [string]$ApimSku = "Developer",
    [string]$AcrName = "sreagentmcpacr"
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
Write-Host "   ACR: $AcrName" -ForegroundColor White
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

# Get ACR credentials and set them
Write-Host ""
Write-Host "🔐 Fetching ACR credentials..." -ForegroundColor Cyan
$acrPassword = az acr credential show --name $AcrName --query "passwords[0].value" -o tsv 2>$null
if ($acrPassword) {
    azd env set ACR_USERNAME $AcrName
    azd env set ACR_PASSWORD $acrPassword
    Write-Host "   ✅ ACR credentials configured" -ForegroundColor Green
} else {
    Write-Host "   ⚠️ Could not fetch ACR credentials. You may need to set them manually:" -ForegroundColor Yellow
    Write-Host "      azd env set ACR_USERNAME <acr-username>" -ForegroundColor White
    Write-Host "      azd env set ACR_PASSWORD <acr-password>" -ForegroundColor White
}

Write-Host ""
Write-Host "🔄 Starting deployment with azd provision..." -ForegroundColor Cyan
Write-Host "   This will take 30-45 minutes for APIM provisioning." -ForegroundColor Yellow
Write-Host ""

# Run azd provision (no code to deploy, just infra)
azd provision --no-prompt

if ($LASTEXITCODE -eq 0) {
    Write-Host ""
    Write-Host "═══════════════════════════════════════════════════════════════" -ForegroundColor Cyan
    Write-Host "  ✅ Deployment Successful!" -ForegroundColor Green
    Write-Host "═══════════════════════════════════════════════════════════════" -ForegroundColor Cyan
    Write-Host ""
    
    # Get deployment outputs
    Write-Host "📋 Deployment Outputs:" -ForegroundColor Yellow
    $apimUrl = azd env get-value APIM_GATEWAY_URL 2>$null
    $mcpUrl = azd env get-value MCP_SERVER_URL 2>$null
    $resourceToken = azd env get-value RESOURCE_TOKEN 2>$null
    
    Write-Host "   APIM Gateway: $apimUrl" -ForegroundColor White
    Write-Host "   MCP Server: $mcpUrl" -ForegroundColor White
    Write-Host "   API Key: demo-api-key-$resourceToken" -ForegroundColor White
    Write-Host ""
    
    # Test the deployment
    Write-Host "🧪 Testing deployment..." -ForegroundColor Cyan
    $testUrl = "$apimUrl/log-analytics/mcp/"
    $apiKey = "demo-api-key-$resourceToken"
    
    try {
        $headers = @{ 
            "Content-Type" = "application/json"
            "X-API-Key" = $apiKey
        }
        $body = '{"jsonrpc":"2.0","id":1,"method":"tools/list"}'
        $response = Invoke-RestMethod -Uri $testUrl -Method POST -Headers $headers -Body $body
        Write-Host "   ✅ MCP tools/list successful!" -ForegroundColor Green
    } catch {
        Write-Host "   ⚠️ Test failed (this may be normal if APIM is still warming up)" -ForegroundColor Yellow
        Write-Host "   Try again in a few minutes with:" -ForegroundColor White
        Write-Host "      `$headers = @{ 'Content-Type' = 'application/json'; 'X-API-Key' = '$apiKey' }" -ForegroundColor White
        Write-Host "      Invoke-RestMethod -Uri '$testUrl' -Method POST -Headers `$headers -Body '{`"jsonrpc`":`"2.0`",`"id`":1,`"method`":`"tools/list`"}'" -ForegroundColor White
    }
    
    Write-Host ""
    Write-Host "📚 Next Steps:" -ForegroundColor Yellow
    Write-Host "   1. Test the MCP endpoint through APIM" -ForegroundColor White
    Write-Host "   2. Configure OAuth2 in APIM policies (optional)" -ForegroundColor White
    Write-Host "   3. Add the MCP connector to your SRE Agent" -ForegroundColor White
    Write-Host "   4. Run 'azd down' when done to clean up resources" -ForegroundColor White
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
