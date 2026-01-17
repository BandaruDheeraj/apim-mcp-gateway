# Post-provision script for APIM MCP Gateway sample
# Updates APIM named values with actual Entra ID configuration

param(
    [string]$EnvironmentName = $env:AZURE_ENV_NAME,
    [string]$ResourceGroup = "rg-$EnvironmentName"
)

Write-Host "🔧 Post-provision: Configuring APIM and Entra ID..." -ForegroundColor Cyan

# Get environment variables from azd
$tenantId = $env:AZURE_TENANT_ID
if (-not $tenantId) {
    $tenantId = (az account show --query tenantId -o tsv)
}

Write-Host "📌 Tenant ID: $tenantId" -ForegroundColor Green

# Get APIM name
$apimName = (az apim list --resource-group $ResourceGroup --query "[0].name" -o tsv)
if (-not $apimName) {
    Write-Host "⚠️ APIM not found. It may still be provisioning (takes 30-45 min)." -ForegroundColor Yellow
    Write-Host "   Run this script again after APIM is ready." -ForegroundColor Yellow
    exit 0
}

Write-Host "📌 APIM Name: $apimName" -ForegroundColor Green

# Update Tenant ID named value
Write-Host "🔄 Updating TenantId named value..." -ForegroundColor Cyan
az apim nv update `
    --resource-group $ResourceGroup `
    --service-name $apimName `
    --named-value-id TenantId `
    --value $tenantId `
    --output none 2>$null

if ($LASTEXITCODE -ne 0) {
    Write-Host "⚠️ Could not update TenantId. Creating new named value..." -ForegroundColor Yellow
    az apim nv create `
        --resource-group $ResourceGroup `
        --service-name $apimName `
        --named-value-id TenantId `
        --display-name TenantId `
        --value $tenantId `
        --output none
}

# Check if Entra ID app registration exists
Write-Host ""
Write-Host "🔐 Entra ID Configuration" -ForegroundColor Cyan
Write-Host "=" * 50

$existingApp = az ad app list --display-name "SRE Agent MCP Client" --query "[0].appId" -o tsv 2>$null

if ($existingApp) {
    Write-Host "✅ Found existing app registration: $existingApp" -ForegroundColor Green
    
    # Update SREAgentAppId named value
    az apim nv update `
        --resource-group $ResourceGroup `
        --service-name $apimName `
        --named-value-id SREAgentAppId `
        --value $existingApp `
        --output none 2>$null
} else {
    Write-Host "ℹ️ No Entra ID app registration found." -ForegroundColor Yellow
    Write-Host ""
    Write-Host "To enable OAuth2 authentication, create app registrations:" -ForegroundColor White
    Write-Host ""
    Write-Host "  1. Create 'MCP Gateway API' app (resource):" -ForegroundColor Cyan
    Write-Host "     az ad app create --display-name 'MCP Gateway API'" -ForegroundColor Gray
    Write-Host ""
    Write-Host "  2. Create 'SRE Agent MCP Client' app (client):" -ForegroundColor Cyan
    Write-Host "     az ad app create --display-name 'SRE Agent MCP Client'" -ForegroundColor Gray
    Write-Host ""
    Write-Host "  3. Grant client permission to call the API" -ForegroundColor Cyan
    Write-Host ""
    Write-Host "  4. Update APIM named values and uncomment OAuth2 policy" -ForegroundColor Cyan
}

# Grant MCP server identity Log Analytics Reader role
Write-Host ""
Write-Host "🔑 Granting Log Analytics Reader role to MCP server..." -ForegroundColor Cyan

$mcpPrincipalId = (az containerapp show `
    --name log-analytics-mcp `
    --resource-group $ResourceGroup `
    --query "identity.userAssignedIdentities.*.principalId" `
    -o tsv 2>$null)

$workspaceId = (az monitor log-analytics workspace list `
    --resource-group $ResourceGroup `
    --query "[0].id" `
    -o tsv 2>$null)

if ($mcpPrincipalId -and $workspaceId) {
    az role assignment create `
        --assignee-object-id $mcpPrincipalId `
        --assignee-principal-type ServicePrincipal `
        --role "Log Analytics Reader" `
        --scope $workspaceId `
        --output none 2>$null
    
    Write-Host "✅ Role assignment created" -ForegroundColor Green
} else {
    Write-Host "⚠️ Could not create role assignment. MCP server or workspace not found." -ForegroundColor Yellow
}

Write-Host ""
Write-Host "✅ Post-provision complete!" -ForegroundColor Green
