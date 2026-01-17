# Enterprise MCP Gateway with Azure API Management

Demonstrate how to expose MCP servers through Azure API Management for **enterprise-grade security**, including OAuth2 authentication, rate limiting, caching, and centralized access control.

## Scenario Overview

**Problem**: You're deploying multiple MCP servers for Azure SRE Agent, but simple API key authentication isn't sufficient for enterprise requirements. You need OAuth2/Entra ID authentication, rate limiting, audit trails, and the ability to instantly revoke access.

**SRE Agent Value**: By placing Azure API Management in front of your MCP servers, you get enterprise-grade security controls while maintaining the flexibility of the MCP pattern.

## Architecture

```
┌─────────────────────────────────────────────────────────────────────────────┐
│                    Azure API Management (Enterprise Gateway)                │
│                                                                             │
│  Policies:                                                                  │
│  • OAuth2 with Entra ID        • Rate limiting (1000 req/hour)             │
│  • JWT validation               • Response caching (5 min TTL)              │
│  • IP allowlisting             • Request/response logging                  │
│                                                                             │
│  ┌─────────────────┐  ┌─────────────────┐  ┌─────────────────┐            │
│  │  /log-analytics │  │  /kubernetes    │  │  /cosmos-db     │            │
│  │     /mcp/       │  │     /mcp/       │  │     /mcp/       │            │
│  └────────┬────────┘  └────────┬────────┘  └────────┬────────┘            │
└───────────┼────────────────────┼────────────────────┼──────────────────────┘
            │                    │                    │
            ▼                    ▼                    ▼
     ┌──────────────┐    ┌──────────────┐    ┌──────────────┐
     │Log Analytics │    │  Kubernetes  │    │  Cosmos DB   │
     │  MCP Server  │    │  MCP Server  │    │  MCP Server  │
     │  (Internal)  │    │  (Internal)  │    │  (Internal)  │
     └──────────────┘    └──────────────┘    └──────────────┘
```

## Key Benefits

| Capability | Without APIM | With APIM |
|------------|-------------|-----------|
| 🔐 **Authentication** | API key per MCP server | Centralized OAuth2/Entra ID |
| 🚦 **Rate Limiting** | None or per-server | Unified quotas across all MCPs |
| 📊 **Monitoring** | Per-server logs | Single Application Insights |
| 🔄 **Caching** | None | Response caching reduces load |
| 📝 **Audit Trail** | Scattered logs | Centralized request/response logs |
| ⚡ **Revocation** | Update each server | Single policy change |

## Prerequisites

- Azure subscription with Contributor access
- Azure CLI installed
- Entra ID tenant

## Quick Start

### 1. Deploy API Management

```powershell
# Create resource group
az group create --name apim-mcp-gateway-rg --location eastus

# Create APIM instance (Developer tier - takes 30-45 min)
az apim create `
  --name mcp-gateway `
  --resource-group apim-mcp-gateway-rg `
  --publisher-name "Contoso" `
  --publisher-email "admin@contoso.com" `
  --sku-name Developer
```

### 2. Deploy MCP Server Backend

```powershell
# Create Container Apps environment
az containerapp env create `
  --name mcp-servers-env `
  --resource-group apim-mcp-gateway-rg `
  --location eastus

# Deploy with INTERNAL ingress (APIM will be the entry point)
az containerapp create `
  --name log-analytics-mcp `
  --resource-group apim-mcp-gateway-rg `
  --environment mcp-servers-env `
  --image ghcr.io/bandarudheeraj/log-analytics-mcp:latest `
  --target-port 8000 `
  --ingress internal `
  --env-vars "LOG_ANALYTICS_WORKSPACE_ID=your-workspace-id"
```

### 3. Configure APIM Backend

```powershell
# Create backend pointing to Container App
az apim backend create `
  --resource-group apim-mcp-gateway-rg `
  --service-name mcp-gateway `
  --backend-id log-analytics-mcp `
  --url "https://log-analytics-mcp.internal.eastus.azurecontainerapps.io"
```

### 4. Create API in APIM

```powershell
# Create API
az apim api create `
  --resource-group apim-mcp-gateway-rg `
  --service-name mcp-gateway `
  --api-id log-analytics-mcp `
  --path log-analytics `
  --display-name "Log Analytics MCP"

# Create operation for MCP endpoint
az apim api operation create `
  --resource-group apim-mcp-gateway-rg `
  --service-name mcp-gateway `
  --api-id log-analytics-mcp `
  --operation-id mcp-post `
  --display-name "MCP POST" `
  --method POST `
  --url-template "/mcp/"
```

### 5. Apply Security Policies

Create `policy.xml`:

```xml
<policies>
    <inbound>
        <base />
        
        <!-- OAuth2 Validation -->
        <validate-azure-ad-token tenant-id="{{TenantId}}">
            <client-application-ids>
                <application-id>{{SREAgentAppId}}</application-id>
            </client-application-ids>
        </validate-azure-ad-token>
        
        <!-- Rate Limiting: 1000 requests per hour -->
        <rate-limit-by-key calls="1000" renewal-period="3600" 
            counter-key="@(context.Subscription.Id)" />
        
        <!-- Set backend -->
        <set-backend-service backend-id="log-analytics-mcp" />
    </inbound>
    
    <backend>
        <base />
    </backend>
    
    <outbound>
        <base />
        <!-- Cache responses for 5 minutes -->
        <cache-store duration="300" />
    </outbound>
</policies>
```

Apply the policy:
```powershell
az apim api policy create `
  --resource-group apim-mcp-gateway-rg `
  --service-name mcp-gateway `
  --api-id log-analytics-mcp `
  --policy-format xml `
  --value-path ./policy.xml
```

### 6. Configure SRE Agent

```yaml
name: EnterpriseObservabilityAgent
description: Query Azure resources through enterprise MCP gateway

mcp_tools:
  - LogAnalyticsMCP

tool_definitions:
  LogAnalyticsMCP:
    type: mcp
    transport: streamable_http
    url: https://mcp-gateway.azure-api.net/log-analytics/mcp/
    auth:
      type: oauth2
      tenant_id: ${TENANT_ID}
      client_id: ${CLIENT_ID}
      client_secret: ${CLIENT_SECRET}
      scope: api://${APIM_APP_ID}/.default
```

### 7. Test the Gateway

```powershell
# Get OAuth2 token
$token = (az account get-access-token --resource api://$APIM_APP_ID --query accessToken -o tsv)

# Call MCP through APIM
curl -X POST "https://mcp-gateway.azure-api.net/log-analytics/mcp/" `
  -H "Authorization: Bearer $token" `
  -H "Content-Type: application/json" `
  -d '{"jsonrpc":"2.0","method":"tools/call","params":{"name":"list_tables"},"id":1}'
```

### 8. Cleanup

```powershell
az group delete --name apim-mcp-gateway-rg --yes --no-wait
```

## Files in This Sample

| File | Description |
|------|-------------|
| `azure.yaml` | Azure Developer CLI configuration |
| `deploy-sample.ps1` | Full deployment script |
| `policy.xml` | APIM policy with OAuth2, rate limiting |
| `cleanup.ps1` | Delete all resources |
| `blog-post.md` | Full tutorial article |
| `infra/` | Bicep infrastructure templates |
| `src/` | MCP server source code |

## Estimated Cost

| Resource | Monthly Cost | Notes |
|----------|-------------|-------|
| API Management (Developer) | ~$50 | Not for production |
| API Management (Basic) | ~$150 | Small production |
| API Management (Standard) | ~$700 | Production with SLA |
| Container Apps | ~$50-100 | MCP server backend |
| Application Insights | Variable | Based on data volume |

> 💡 **Tip**: Use Developer tier for learning, Basic or Standard for production.

## Security Features

### 1. OAuth2 + Entra ID
- Token-based authentication (no static API keys)
- Per-client identity
- Configurable token expiry

### 2. Rate Limiting
- Per-client quotas
- Prevent abuse and DoS
- Graceful degradation

### 3. Audit Trail
- Full request/response logging
- Application Insights integration
- Compliance-ready

### 4. Instant Revocation
- Revoke a client's app registration
- No need to rotate keys everywhere

## When to Use This Pattern

### ✅ Good Fit:
- Multiple MCP servers to manage
- Enterprise compliance requirements
- Need OAuth2 instead of API keys
- Rate limiting is required
- Existing APIM infrastructure

### ❌ Consider Alternatives:
- Single MCP server (use Container Apps directly)
- Dev/test environments (simpler is better)
- Cost-sensitive scenarios (APIM adds ~$50-700/month)

## Combining with Private Link

For maximum security, combine APIM with Private VNet pattern:

1. Deploy APIM in Premium tier with VNet integration
2. Deploy MCP servers with internal-only ingress
3. Deploy backend services with Private Link
4. Connect SRE Agent via ExpressRoute/VPN

This provides zero public internet exposure while maintaining full enterprise controls.

## Next Steps

- Add more MCP servers (Kubernetes, Cosmos DB, SQL)
- Configure custom domains
- Set up alerts for rate limit violations
- Integrate with existing APIM infrastructure

## Related Samples

- [Private VNet Observability](../private-vnet-observability/) - MCP servers in private VNets
- [Log Analytics MCP Server](https://github.com/BandaruDheeraj/log-analytics-mcp-server) - The MCP server used in this sample
