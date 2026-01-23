# Secure MCP Access with Azure API Management Gateway

Demonstrate how to use Azure API Management as a **secure gateway** to expose MCP servers to Azure SRE Agent with enterprise-grade policies, authentication, and monitoring.

## Scenario Overview

**Problem**: You have MCP servers providing access to Azure resources (Log Analytics, Kubernetes, etc.), but you need enterprise controls: rate limiting, authentication, audit logging, and a single entry point for multiple backends.

**Solution**: Azure API Management acts as a secure gateway in front of your MCP servers. APIM provides OAuth2 authentication, rate limiting, caching, request logging, and can route to multiple MCP backends through a single endpoint.

## Architecture

```
┌──────────────────────────────────────────────────────────────────────────────┐
│                                 INTERNET                                      │
│                                                                               │
│                           ❌ CLI BLOCKED                                      │
│                 az monitor log-analytics query → DENIED                       │
└───────────────────────────────────┬──────────────────────────────────────────┘
                                    │
                                    ▼
┌──────────────────────────────────────────────────────────────────────────────┐
│                    Azure API Management (Developer SKU)                       │
│                                                                               │
│  • OAuth2/Entra ID Auth      • Rate Limiting     • Request Logging           │
│  • API Key validation        • Policy Enforcement                            │
│  • Centralized entry point for MCP access                                    │
│                                                                               │
│  https://apim-xxx.azure-api.net/log-analytics/mcp/                          │
└────────────────────────────────────┬─────────────────────────────────────────┘
                                     │ HTTPS (Public)
                                     ▼
┌──────────────────────────────────────────────────────────────────────────────┐
│                     Virtual Network (10.0.0.0/16)                             │
│                                                                               │
│  ┌──────────────────────────────┐     ┌──────────────────────────────────┐  │
│  │   Container Apps Subnet       │     │   Private Endpoints Subnet       │  │
│  │        (10.0.0.0/23)          │     │        (10.0.2.0/24)             │  │
│  │                               │     │                                   │  │
│  │  ┌─────────────────────────┐  │     │  ┌─────────────────────────────┐ │  │
│  │  │   Log Analytics MCP     │  │     │  │  AMPLS Private Endpoint     │ │  │
│  │  │        Server           │──┼─────┼─▶│                             │ │  │
│  │  │                         │  │     │  └──────────────┬──────────────┘ │  │
│  │  │  🔑 API Key Protected   │  │     │                 │                │  │
│  │  │  External ingress       │  │     └─────────────────┼────────────────┘  │
│  │  │  VNet-integrated        │  │                       │                    │
│  │  └─────────────────────────┘  │                       │                    │
│  └──────────────────────────────┘                        │                    │
└──────────────────────────────────────────────────────────┼────────────────────┘
                                                           │ Private Link
                                                           ▼
┌──────────────────────────────────────────────────────────────────────────────┐
│                   Azure Monitor Private Link Scope (AMPLS)                    │
│                                                                               │
│   queryAccessMode: PrivateOnly  ◀── BLOCKS public queries                    │
│                                                                               │
│   ┌───────────────────────────────────────────────────────────────────────┐  │
│   │              Log Analytics Workspace (PRIVATE)                         │  │
│   │                                                                        │  │
│   │   publicNetworkAccessForQuery: Disabled  ◀── CLI/Portal BLOCKED       │  │
│   └───────────────────────────────────────────────────────────────────────┘  │
└──────────────────────────────────────────────────────────────────────────────┘
```

> 💡 **Note**: This sample uses an **external Container App** with API key validation for cost efficiency (~$50/mo APIM Developer). For **true network isolation** where APIM is the only entry point, see the "True Network Isolation" section in the [blog post](./blog-post.md) which requires **Premium APIM** (~$700/mo) with VNet integration.

**Request Flow:**
1. SRE Agent calls APIM gateway endpoint (external)
2. APIM validates API key (or OAuth2 token if configured)
3. APIM applies rate limiting and logs the request
4. APIM routes to MCP Server (external Container App with API key)
5. MCP Server uses managed identity + Private Link to query Log Analytics
6. Response flows back through APIM (logged + cached)

**Why This Works (and CLI Doesn't):**
- The Log Analytics workspace has `publicNetworkAccessForQuery: Disabled`
- Direct CLI queries from outside the VNet are **BLOCKED**
- The MCP Server runs in a VNet-integrated Container Apps Environment
- The MCP Server has Private Link access to AMPLS (Azure Monitor Private Link Scope)
- The MCP Server **CAN** query Log Analytics via the private connection
- This demonstrates how MCP bridges access to locked-down resources

## Key Benefits

| Challenge | Without MCP Gateway | With MCP Gateway |
|-----------|---------------------|------------------|
| 🔒 **Private Resources** | CLI blocked by network rules | MCP bridges via Private Link |
| 🔐 **Authentication** | API keys per MCP server | Centralized OAuth2/Entra ID |
| ⚡ **Rate Limiting** | None - risk of overload | Per-client quotas and throttling |
| 📊 **Monitoring** | Scattered logs | Unified Application Insights |
| 🔄 **Multiple Backends** | Multiple URLs to manage | Single gateway endpoint |
| 🛡️ **Security Policies** | Implemented per-server | Centralized policy management |
| 📝 **Audit Trail** | Limited visibility | Full request/response logging |

### Private Resource Access - The Core Value Proposition

**The Problem:**
```powershell
# This FAILS from your laptop - Log Analytics blocks public queries
az monitor log-analytics query --workspace $workspaceId --analytics-query "Heartbeat | take 5"
# ERROR: Access denied. publicNetworkAccessForQuery: Disabled
```

**The Solution:**
```powershell
# This WORKS via MCP Gateway - MCP Server has Private Link access
curl -X POST "https://your-apim.azure-api.net/log-analytics/mcp/" \
  -H "Authorization: Bearer $token" \
  -d '{"jsonrpc":"2.0","method":"tools/call","params":{"name":"query_logs","arguments":{"query":"Heartbeat | take 5"}},"id":1}'
# SUCCESS: Query results returned via MCP Server inside VNet
```

## ✅ Tested and Verified (January 2026)

This sample was tested end-to-end with the following results:

| Component | Status | Notes |
|-----------|--------|-------|
| Container Image Build | ✅ | Built via `az acr build` to `sreagentmcpacr` |
| MCP Server (Container Apps) | ✅ | External ingress, VNet-integrated, API key protected |
| VNet + Private Link | ✅ | AMPLS with `queryAccessMode: PrivateOnly` |
| Managed Identity + RBAC | ✅ | Log Analytics Reader role assigned |
| MCP `tools/list` | ✅ | Returns 5 tools (query_logs, list_tables, etc.) |
| MCP `list_tables` | ✅ | Successfully queries private Log Analytics workspace |
| APIM Gateway | ✅ | Developer SKU, routes to MCP backend with API key |
| APIM → MCP → Private LA | ✅ | Full E2E flow through gateway works |

**Test Environment:**
- APIM: `apim-apim-mcp-vnet-test-sdtn6z2y5uxmy.azure-api.net`
- MCP Server: `log-analytics-mcp.agreeablesea-122937a2.eastus2.azurecontainerapps.io`
- Log Analytics Workspace ID: `87fb2e86-b0f2-492c-be65-6a819471dc66`
- API Key: `demo-api-key-sdtn6z2y5uxmy`

**Sample Test Command:**
```powershell
$headers = @{ "Content-Type" = "application/json"; "X-API-Key" = "demo-api-key-xxx" }
$body = '{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"list_tables"}}'
Invoke-RestMethod -Uri "https://apim-xxx.azure-api.net/log-analytics/mcp/" -Method POST -Headers $headers -Body $body
```

## Prerequisites

- Azure subscription with Contributor access
- Azure CLI installed
- Entra ID tenant

## Quick Start

### 1. Use Existing or Deploy API Management

**Option A: Use an existing APIM instance (recommended)**
```powershell
# List existing APIM instances
az apim list --query "[].{name:name,rg:resourceGroup,sku:sku.name}" -o table

# Use an existing instance - no deployment wait time!
$apimName = "your-existing-apim"
$apimRg = "your-resource-group"
```

**Option B: Deploy a new APIM instance (30-45 min)**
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

### 2. Build and Push Container Image

> ⚠️ **The container image must be built first.** The image `ghcr.io/bandarudheeraj/log-analytics-mcp:latest` does not exist publicly.

```powershell
# Build using Azure Container Registry (no local Docker needed)
az acr build `
  --registry <your-acr-name> `
  --image log-analytics-mcp:latest `
  ./prototypes/log-analytics-mcp-server
```

### 3. Deploy MCP Server Backend

```powershell
# Create Container Apps environment
az containerapp env create `
  --name mcp-servers-env `
  --resource-group apim-mcp-gateway-rg `
  --location eastus

# Deploy with ACR image and credentials
az containerapp create `
  --name log-analytics-mcp `
  --resource-group apim-mcp-gateway-rg `
  --environment mcp-servers-env `
  --image <your-acr-name>.azurecr.io/log-analytics-mcp:latest `
  --registry-server <your-acr-name>.azurecr.io `
  --target-port 8000 `
  --ingress external `
  --env-vars "LOG_ANALYTICS_WORKSPACE_ID=your-workspace-id"
```

### 4. Configure APIM Backend

```powershell
# Create backend pointing to Container App
az apim backend create `
  --resource-group apim-mcp-gateway-rg `
  --service-name mcp-gateway `
  --backend-id log-analytics-mcp `
  --url "https://log-analytics-mcp.internal.eastus.azurecontainerapps.io"
```

### 5. Create API in APIM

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

### 6. Apply Security Policies

Create `policy.xml`:

> ⚠️ **IMPORTANT**: `renewal-period` must be 1-300 seconds. `cache-store` requires `cache-lookup` in inbound.

```xml
<policies>
    <inbound>
        <base />
        
        <!-- OAuth2 Validation (uncomment after Entra ID setup) -->
        <!--
        <validate-azure-ad-token tenant-id="{{TenantId}}">
            <client-application-ids>
                <application-id>{{SREAgentAppId}}</application-id>
            </client-application-ids>
        </validate-azure-ad-token>
        -->
        
        <!-- Rate Limiting: 100 requests per 5 min (max 300 seconds) -->
        <rate-limit calls="100" renewal-period="300" />
        
        <!-- Set backend -->
        <set-backend-service backend-id="log-analytics-mcp" />
        
        <!-- Cache lookup (REQUIRED for cache-store) -->
        <cache-lookup vary-by-developer="false" vary-by-developer-groups="false" downstream-caching-type="none" />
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

### 7. Configure SRE Agent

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

### 8. Test the Gateway

```powershell
# Get OAuth2 token
$token = (az account get-access-token --resource api://$APIM_APP_ID --query accessToken -o tsv)

# Call MCP through APIM
curl -X POST "https://mcp-gateway.azure-api.net/log-analytics/mcp/" `
  -H "Authorization: Bearer $token" `
  -H "Content-Type: application/json" `
  -d '{"jsonrpc":"2.0","method":"tools/call","params":{"name":"list_tables"},"id":1}'
```

### 9. Cleanup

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
- **Multiple MCP servers** - Single gateway endpoint for Log Analytics, Kubernetes, Cosmos DB MCPs
- **Enterprise authentication** - Need OAuth2/Entra ID instead of API keys
- **Rate limiting required** - Protect backends from overload or abuse
- **Audit requirements** - Full request/response logging to Application Insights
- **Existing APIM infrastructure** - Leverage existing investment (no new deployment!)
- **Caching needs** - Cache frequent queries to reduce backend load

### ❌ Consider Alternatives:
- **Single MCP server, simple auth** - Direct access with API key is simpler
- **Dev/test only** - Skip APIM overhead, use Container Apps directly
- **Cost-sensitive** - APIM adds cost (~$50-700/month depending on tier)
- **Private VNet requirement** - See the [Private VNet Observability](../private-vnet-observability/) sample instead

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
