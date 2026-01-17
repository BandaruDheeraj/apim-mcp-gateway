#!/bin/bash
# Post-provision script for APIM MCP Gateway sample
# Updates APIM named values with actual Entra ID configuration

set -e

ENVIRONMENT_NAME="${AZURE_ENV_NAME}"
RESOURCE_GROUP="rg-${ENVIRONMENT_NAME}"

echo "🔧 Post-provision: Configuring APIM and Entra ID..."

# Get tenant ID
TENANT_ID="${AZURE_TENANT_ID:-$(az account show --query tenantId -o tsv)}"
echo "📌 Tenant ID: $TENANT_ID"

# Get APIM name
APIM_NAME=$(az apim list --resource-group "$RESOURCE_GROUP" --query "[0].name" -o tsv 2>/dev/null)
if [ -z "$APIM_NAME" ]; then
    echo "⚠️ APIM not found. It may still be provisioning (takes 30-45 min)."
    echo "   Run this script again after APIM is ready."
    exit 0
fi

echo "📌 APIM Name: $APIM_NAME"

# Update Tenant ID named value
echo "🔄 Updating TenantId named value..."
az apim nv update \
    --resource-group "$RESOURCE_GROUP" \
    --service-name "$APIM_NAME" \
    --named-value-id TenantId \
    --value "$TENANT_ID" \
    --output none 2>/dev/null || \
az apim nv create \
    --resource-group "$RESOURCE_GROUP" \
    --service-name "$APIM_NAME" \
    --named-value-id TenantId \
    --display-name TenantId \
    --value "$TENANT_ID" \
    --output none

# Check for existing app registration
echo ""
echo "🔐 Entra ID Configuration"
echo "=================================================="

EXISTING_APP=$(az ad app list --display-name "SRE Agent MCP Client" --query "[0].appId" -o tsv 2>/dev/null)

if [ -n "$EXISTING_APP" ]; then
    echo "✅ Found existing app registration: $EXISTING_APP"
    
    az apim nv update \
        --resource-group "$RESOURCE_GROUP" \
        --service-name "$APIM_NAME" \
        --named-value-id SREAgentAppId \
        --value "$EXISTING_APP" \
        --output none 2>/dev/null
else
    echo "ℹ️ No Entra ID app registration found."
    echo ""
    echo "To enable OAuth2 authentication, create app registrations:"
    echo ""
    echo "  1. Create 'MCP Gateway API' app (resource):"
    echo "     az ad app create --display-name 'MCP Gateway API'"
    echo ""
    echo "  2. Create 'SRE Agent MCP Client' app (client):"
    echo "     az ad app create --display-name 'SRE Agent MCP Client'"
    echo ""
    echo "  3. Grant client permission to call the API"
    echo ""
    echo "  4. Update APIM named values and uncomment OAuth2 policy"
fi

# Grant Log Analytics Reader role
echo ""
echo "🔑 Granting Log Analytics Reader role to MCP server..."

MCP_PRINCIPAL_ID=$(az containerapp show \
    --name log-analytics-mcp \
    --resource-group "$RESOURCE_GROUP" \
    --query "identity.userAssignedIdentities.*.principalId" \
    -o tsv 2>/dev/null)

WORKSPACE_ID=$(az monitor log-analytics workspace list \
    --resource-group "$RESOURCE_GROUP" \
    --query "[0].id" \
    -o tsv 2>/dev/null)

if [ -n "$MCP_PRINCIPAL_ID" ] && [ -n "$WORKSPACE_ID" ]; then
    az role assignment create \
        --assignee-object-id "$MCP_PRINCIPAL_ID" \
        --assignee-principal-type ServicePrincipal \
        --role "Log Analytics Reader" \
        --scope "$WORKSPACE_ID" \
        --output none 2>/dev/null || true
    
    echo "✅ Role assignment created"
else
    echo "⚠️ Could not create role assignment. MCP server or workspace not found."
fi

echo ""
echo "✅ Post-provision complete!"
