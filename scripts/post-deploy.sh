#!/bin/bash
# Post-deploy script for APIM MCP Gateway sample
# Shows deployment outputs and next steps

set -e

ENVIRONMENT_NAME="${AZURE_ENV_NAME}"
RESOURCE_GROUP="rg-${ENVIRONMENT_NAME}"

echo ""
echo "═══════════════════════════════════════════════════════════════"
echo "  🚀 APIM MCP Gateway Deployment Complete!"
echo "═══════════════════════════════════════════════════════════════"
echo ""

# Get APIM gateway URL
APIM_GATEWAY_URL="${APIM_GATEWAY_URL:-$(az apim list --resource-group "$RESOURCE_GROUP" --query "[0].gatewayUrl" -o tsv 2>/dev/null)}"

# Get MCP server URL
MCP_SERVER_URL="${MCP_SERVER_URL}"
if [ -z "$MCP_SERVER_URL" ]; then
    MCP_FQDN=$(az containerapp show --name log-analytics-mcp --resource-group "$RESOURCE_GROUP" --query "properties.configuration.ingress.fqdn" -o tsv 2>/dev/null)
    if [ -n "$MCP_FQDN" ]; then
        MCP_SERVER_URL="https://$MCP_FQDN"
    fi
fi

echo "📍 Deployment Details:"
echo ""

if [ -n "$APIM_GATEWAY_URL" ]; then
    echo "   APIM Gateway URL:"
    echo "   $APIM_GATEWAY_URL"
    echo ""
    echo "   MCP Endpoint (via APIM):"
    echo "   ${APIM_GATEWAY_URL}log-analytics/mcp/"
else
    echo "   ⏳ APIM is still provisioning (takes 30-45 min)"
    echo "   Run 'azd env get-values' after it completes to see the URLs"
fi

echo ""

if [ -n "$MCP_SERVER_URL" ]; then
    echo "   MCP Server URL (direct):"
    echo "   $MCP_SERVER_URL"
fi

echo ""
echo "═══════════════════════════════════════════════════════════════"
echo "  📋 Next Steps"
echo "═══════════════════════════════════════════════════════════════"
echo ""
echo "1. Test the gateway (after APIM is ready):"
echo ""
echo "   curl -X POST '${APIM_GATEWAY_URL}log-analytics/mcp/' \\"
echo "     -H 'Content-Type: application/json' \\"
echo "     -d '{\"jsonrpc\":\"2.0\",\"method\":\"tools/list\",\"id\":1}'"
echo ""
echo "2. Configure OAuth2 (optional but recommended):"
echo ""
echo "   # Create app registrations"
echo "   az ad app create --display-name 'MCP Gateway API'"
echo "   az ad app create --display-name 'SRE Agent MCP Client'"
echo ""
echo "   # Then uncomment OAuth2 policy in APIM"
echo ""
echo "3. Configure SRE Agent:"
echo ""
echo "   Add this MCP connection in SRE Agent portal:"
echo "   - URL: ${APIM_GATEWAY_URL}log-analytics/mcp/"
echo "   - Transport: HTTP (Streamable)"
echo "   - Auth: OAuth2 (if configured) or API Key"
echo ""
echo "4. Monitor in Azure Portal:"
echo ""
echo "   - APIM Analytics: View request/response metrics"
echo "   - Application Insights: View traces and dependencies"
echo ""
echo "5. Cleanup when done:"
echo ""
echo "   azd down"
echo ""
echo "═══════════════════════════════════════════════════════════════"
echo ""
