# Debug Private VNet Resources with Azure API Management

Demonstrate how to use Azure API Management as a **secure bridge** to debug and query resources protected by private VNets using Azure SRE Agent.

## Scenario Overview

**Problem**: Your databases, APIs, and services are locked inside a private VNet for security. But when something breaks at 2 AM, Azure SRE Agent can't reach them to help you debug—it runs in the cloud and has no network path to your private resources.

**Solution**: Azure API Management with VNet integration acts as a secure bridge. APIM sits inside your VNet (accessing private resources) while exposing a public endpoint (for SRE Agent to connect). Your resources stay private, but SRE Agent can still help you debug.

## Architecture

```
┌─────────────────────────────────────────────────────────────────────────────┐
│                              Private VNet                                    │
│  ┌───────────────────────────────────────────────────────────────────────┐  │
│  │                                                                        │  │
│  │   ┌──────────────┐    ┌──────────────┐    ┌──────────────┐           │  │
│  │   │  Private DB  │    │  Internal    │    │  Private     │           │  │
│  │   │  (SQL/Cosmos)│    │  APIs        │    │  App Service │           │  │
│  │   │  10.0.1.x    │    │  10.0.2.x    │    │  10.0.3.x    │           │  │
│  │   └──────┬───────┘    └──────┬───────┘    └──────┬───────┘           │  │
│  │          │                   │                   │                    │  │
│  │          └───────────────────┼───────────────────┘                    │  │
│  │                              │                                        │  │
│  │                    ┌─────────▼─────────┐                             │  │
│  │                    │   MCP Server      │                             │  │
│  │                    │   (Internal)      │                             │  │
│  │                    │   10.0.4.x        │                             │  │
│  │                    └─────────┬─────────┘                             │  │
│  └──────────────────────────────┼────────────────────────────────────────┘  │
│                                 │                                           │
│  ┌──────────────────────────────▼────────────────────────────────────────┐  │
│  │              Azure API Management (VNet Integrated)                   │  │
│  │                                                                        │  │
│  │  • Public endpoint for SRE Agent    • Routes to internal MCP server  │  │
│  │  • OAuth2 authentication            • Request/response logging       │  │
│  └──────────────────────────────┬────────────────────────────────────────┘  │
└─────────────────────────────────┼───────────────────────────────────────────┘
                                  │ Public Endpoint
                                  ▼
                        ┌──────────────────┐
                        │   Azure SRE      │
                        │     Agent        │
                        │  (Cloud-hosted)  │
                        └──────────────────┘
```

## Key Benefits

| Challenge | Without APIM Bridge | With APIM Bridge |
|-----------|--------------------|-----------------|
| 🔒 **Private Resources** | No access from SRE Agent | Full access via secure gateway |
| 🌐 **Network Topology** | Need VPN/ExpressRoute | Public APIM endpoint works |
| 🔐 **Security Posture** | Expose resources publicly? | Resources stay private |
| 📊 **Debugging at 2 AM** | "Can't reach the database" | "Let me query that for you" |
| 🛡️ **Compliance** | Risk of exposure | Controlled, audited access |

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
- **Resources locked in private VNet** - APIM bridges public SRE Agent to private resources
- **No VPN/ExpressRoute to set up** - Public APIM endpoint avoids complex networking
- **Multiple private backends** - Single entry point to many internal services
- **Enterprise compliance** - Full audit trail, OAuth2, controlled access
- **Existing APIM infrastructure** - Leverage existing investment

### ❌ Consider Alternatives:
- Resources are publicly accessible (direct MCP access)
- Already have VPN/ExpressRoute (deploy MCP server privately)
- Dev/test only (simpler is better)
- Cost-sensitive (VPN may be cheaper than APIM Premium)

## VNet Integration Options

### Option 1: APIM External Mode (Recommended)
APIM has public IP but connects to VNet backends:
```
Internet → APIM (Public) → VNet → MCP Server (Internal) → Private Resources
```

### Option 2: APIM Internal Mode
APIM only accessible from within VNet:
```
VPN/ExpressRoute → VNet → APIM (Private) → MCP Server → Private Resources
```

### Option 3: APIM with Private Endpoints
APIM uses Private Link to reach VNet resources:
```
Internet → APIM (Public) → Private Endpoint → VNet → Private Resources
```

## Next Steps

- Add more MCP servers (Kubernetes, Cosmos DB, SQL)
- Configure custom domains
- Set up alerts for rate limit violations
- Integrate with existing APIM infrastructure

## Related Samples

- [Private VNet Observability](../private-vnet-observability/) - MCP servers in private VNets
- [Log Analytics MCP Server](https://github.com/BandaruDheeraj/log-analytics-mcp-server) - The MCP server used in this sample
