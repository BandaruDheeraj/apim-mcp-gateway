```markdown
---
title: "[Example Pattern] Secure MCP Access with Azure API Management Gateway"
description: "How to use Azure API Management as a secure gateway for MCP servers with enterprise authentication, rate limiting, and monitoring"
author: Azure SRE Agent Team
date: 2026-01-22
tags: [azure, sre-agent, api-management, mcp, gateway, security, enterprise]
---

# Secure MCP Access with Azure API Management Gateway

---

## ⚡ TL;DR

You have MCP servers providing access to Azure resources (Log Analytics, Kubernetes, Cosmos DB), but you need enterprise controls. **Azure API Management** acts as a secure gateway providing OAuth2 authentication, rate limiting, caching, and unified monitoring—all without modifying your MCP servers.

---

## ⚠️ Important: This Is an Example, Not a Prescription

> **🧪 This is a demonstration of what's possible, not necessarily what you should do.**
>
> This sample shows *one way* to use APIM as a secure gateway to private resources. Your production architecture may look different based on your network topology, security requirements, and existing infrastructure.
>
> **💰 This sample deploys real Azure resources that cost money:**
>
> | Resource | Estimated Monthly Cost |
> |----------|------------------------|
> | Azure API Management (Developer tier) | ~$50/month |
> | Azure Container Apps (MCP Server) | ~$50-100/month |
> | Virtual Network | Minimal |
> | Application Insights | Variable (based on data volume) |
>
> **Remember to run `azd down` when you're done experimenting to avoid ongoing charges.**

---

## ✅ What We Tested and Verified (January 2026)

This sample was tested end-to-end with the following results:

| Component | Status | Details |
|-----------|--------|----------|
| **Container Image Build** | ✅ Verified | Built from source, pushed to ACR (`sreagentmcpacr`) |
| **MCP Server Deployment** | ✅ Verified | Container Apps with managed identity |
| **Managed Identity + RBAC** | ✅ Verified | Log Analytics Reader role assigned |
| **MCP `tools/list`** | ✅ Verified | Returns 5 tools (query_logs, list_tables, etc.) |
| **MCP `list_tables`** | ✅ Verified | Successfully queries Log Analytics workspace |
| **APIM Gateway Routing** | ✅ Verified | StandardV2 APIM routes to MCP backend |
| **Full E2E Flow** | ✅ Verified | Client → APIM → MCP → Log Analytics works |

**Test Environment:**
- APIM Gateway: `https://dbandarutest.azure-api.net/log-analytics/mcp/`
- MCP Server: `log-analytics-mcp.ashywave-3716dc72.eastus2.azurecontainerapps.io`
- Used **existing APIM instance** - no 45-minute deployment wait!

> 💡 **Pro Tip**: Reuse an existing APIM instance to avoid long deployment times. APIM Developer tier takes 30-45 minutes to provision.

> 📝 **Lesson Learned**: The APIM `rate-limit` and `rate-limit-by-key` policies have a maximum `renewal-period` of 300 seconds. Values like 3600 will fail validation.

---

## 🎯 The Enterprise MCP Challenge

MCP servers are powerful—they give AI agents access to query logs, check Kubernetes status, and analyze databases. But in enterprise environments, you need more control:

> **🔐 Security teams say:** *"We need proper authentication, not just API keys. And we need audit logs."*

> **📊 Operations teams say:** *"What if someone queries too aggressively and overloads our systems?"*

> **🔧 Platform teams say:** *"We have 5 different MCP servers. Managing separate URLs and credentials is a pain."*

This creates a real need for a **secure gateway** that centralizes access to your MCP servers.

---

## 🌉 The Solution: APIM as a Secure MCP Gateway

Azure API Management sits in front of your MCP servers, providing enterprise-grade controls:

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
│  │  • Rate limiting                    • Security policies              │  │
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

### 💡 Key Benefits

| Challenge | Without APIM Gateway | With APIM Gateway |
|-----------|---------------------|------------------|
| 🔐 **Authentication** | API keys per MCP server | Centralized OAuth2/Entra ID |
| ⚡ **Rate Limiting** | None - risk of overload | Per-client quotas (100 req/5 min) |
| 📊 **Monitoring** | Logs scattered across servers | Unified Application Insights |
| 🔄 **Multiple Backends** | Multiple URLs to manage | Single gateway endpoint |
| 🛡️ **Security Policies** | Implemented per-server | Centralized policy management |
| 📝 **Audit Trail** | Limited visibility | Full request/response logging |
| 💰 **Caching** | Each server implements own | Gateway-level response caching |

---

## 🏗️ Architecture Overview

### Components

| Component | Purpose |
|-----------|---------|
| **Azure API Management** | Gateway with policies, authentication, and routing |
| **MCP Servers** | Backend services (Container Apps or Functions) |
| **Entra ID** | OAuth2 identity provider |
| **Application Insights** | Centralized monitoring and tracing |

### Request Flow

```
┌───────────────┐     ┌───────────────────────────────────────────────────────┐
│   SRE Agent   │     │                  Azure API Management                  │
│               │     │                                                        │
│ "Query my     │────►│  1. Validate OAuth2 token (Entra ID)                 │
│  Kubernetes   │     │  2. Check rate limit (not exceeded)                   │
│  cluster"     │     │  3. Check cache (miss - forward to backend)          │
│               │     │  4. Route to kubernetes-mcp backend                   │
│               │◄────│  5. Log request/response to App Insights              │
│               │     │  6. Return response (cache for 5 min)                 │
└───────────────┘     └───────────────────────────────────────────────────────┘
                                              │
                                              ▼
                                    ┌──────────────────┐
                                    │  Kubernetes MCP  │
                                    │     Server       │
                                    └──────────────────┘
```

---

## 🔐 Security Features

### 1. OAuth2 with Entra ID

Replace API keys with proper OAuth2 authentication:

```xml
<!-- APIM Inbound Policy -->
<inbound>
    <validate-azure-ad-token tenant-id="{{TenantId}}" failed-validation-httpcode="401">
        <client-application-ids>
            <application-id>{{SREAgentAppId}}</application-id>
        </client-application-ids>
        <required-claims>
            <claim name="roles" match="any">
                <value>MCP.Query</value>
            </claim>
        </required-claims>
    </validate-azure-ad-token>
</inbound>
```

### 2. Rate Limiting

Protect your MCP servers from overload:

```xml
<inbound>
    <!-- ⚠️ IMPORTANT: renewal-period must be 1-300 seconds (APIM validation) -->
    <!-- 100 requests per 5 minutes -->
    <rate-limit calls="100" renewal-period="300" />
    
    <!-- For per-subscription rate limiting -->
    <rate-limit-by-key 
        calls="100" 
        renewal-period="300" 
        counter-key="@(context.Subscription.Id)" />
</inbound>
```

> ⚠️ **Tested**: `renewal-period="3600"` fails APIM policy validation. Use max 300 seconds.

### 3. IP Allowlisting

Restrict access to known SRE Agent IP ranges:

```xml
<inbound>
    <ip-filter action="allow">
        <address-range from="52.168.0.0" to="52.168.255.255" />
        <address>13.107.42.16</address>
    </ip-filter>
</inbound>
```

### 4. Response Caching

Cache frequently requested data:

> ⚠️ **IMPORTANT**: `<cache-store>` requires a corresponding `<cache-lookup>` in the inbound policy. APIM will reject policies with `cache-store` but no `cache-lookup`.

```xml
<inbound>
    <!-- ⚠️ REQUIRED: cache-lookup MUST be present when using cache-store -->
    <cache-lookup vary-by-developer="false" vary-by-developer-groups="false" downstream-caching-type="none" />
</inbound>

<outbound>
    <!-- Cache for 5 minutes -->
    <cache-store duration="300" />
</outbound>
```

> ✅ **Tested**: Without `cache-lookup`, APIM returns: "Error in element 'cache-store' on line X, column Y: The corresponding cache lookup policy was not found."

### 5. Request/Response Logging

Full audit trail to Application Insights:

```xml
<inbound>
    <set-variable name="requestId" value="@(Guid.NewGuid().ToString())" />
    <log-to-eventhub logger-id="app-insights-logger">
        @{
            return new JObject(
                new JProperty("requestId", context.Variables["requestId"]),
                new JProperty("method", context.Request.Method),
                new JProperty("url", context.Request.Url.ToString()),
                new JProperty("clientIp", context.Request.IpAddress),
                new JProperty("subscriptionId", context.Subscription.Id),
                new JProperty("timestamp", DateTime.UtcNow.ToString("o"))
            ).ToString();
        }
    </log-to-eventhub>
</inbound>
```

---

## 🚀 Deployment Guide

### Prerequisites

- Azure subscription with Contributor access
- Azure CLI installed
- Entra ID tenant (for OAuth2)

### Step 1: Deploy API Management

```powershell
# Create resource group
az group create --name apim-mcp-gateway-rg --location eastus

# Create APIM instance (Developer tier for demo)
az apim create \
  --name mcp-gateway \
  --resource-group apim-mcp-gateway-rg \
  --publisher-name "Contoso" \
  --publisher-email "admin@contoso.com" \
  --sku-name Developer \
  --location eastus
```

> ⏱️ **Note**: APIM provisioning takes 30-45 minutes for Developer tier.

### Step 2: Build and Push MCP Server Container Image

> ⚠️ **IMPORTANT**: The container image must be built and pushed to Azure Container Registry before deployment. The image `ghcr.io/bandarudheeraj/log-analytics-mcp:latest` does not exist publicly.

```powershell
# Option A: Use Azure Container Registry Build (Recommended)
# Build directly in ACR - no local Docker required
az acr build `
  --registry <your-acr-name> `
  --image log-analytics-mcp:latest `
  --file Dockerfile `
  ./prototypes/log-analytics-mcp-server

# Option B: Build locally and push
docker build -t <your-acr-name>.azurecr.io/log-analytics-mcp:latest ./src/log-analytics-mcp
docker push <your-acr-name>.azurecr.io/log-analytics-mcp:latest
```

### Step 3: Deploy MCP Server to Container Apps

```powershell
# Create Container Apps environment
az containerapp env create `
  --name mcp-servers-env `
  --resource-group apim-mcp-gateway-rg `
  --location eastus

# Deploy Log Analytics MCP Server with ACR image
az containerapp create `
  --name log-analytics-mcp `
  --resource-group apim-mcp-gateway-rg `
  --environment mcp-servers-env `
  --image <your-acr-name>.azurecr.io/log-analytics-mcp:latest `
  --registry-server <your-acr-name>.azurecr.io `
  --registry-username <acr-username> `
  --registry-password <acr-password> `
  --target-port 8000 `
  --ingress external `  # Use internal + APIM Premium for production
  --env-vars "LOG_ANALYTICS_WORKSPACE_ID=your-workspace-id"
```

> ✅ **Tested**: We verified deployment with `sreagentmcpacr.azurecr.io/log-analytics-mcp:latest` using ACR admin credentials.

### Step 4: Configure APIM API

```powershell
# Import MCP API schema
az apim api import \
  --resource-group apim-mcp-gateway-rg \
  --service-name mcp-gateway \
  --api-id log-analytics-mcp \
  --path log-analytics \
  --specification-format OpenAPI \
  --specification-url https://raw.githubusercontent.com/BandaruDheeraj/log-analytics-mcp-server/main/openapi.yaml

# Set backend URL
az apim backend create \
  --resource-group apim-mcp-gateway-rg \
  --service-name mcp-gateway \
  --backend-id log-analytics-mcp-backend \
  --url "https://log-analytics-mcp.internal.eastus.azurecontainerapps.io"
```

### Step 5: Apply Security Policies

Create and apply the full policy:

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
        
        <!-- Rate Limiting: max 300 seconds for renewal-period -->
        <rate-limit calls="100" renewal-period="300" />
        
        <!-- Caching: cache-lookup REQUIRED for cache-store to work -->
        <cache-lookup vary-by-developer="false" vary-by-developer-groups="false" downstream-caching-type="none" />
        
        <!-- Logging -->
        <trace source="mcp-gateway" severity="information">
            <message>@($"MCP Request: {context.Request.Method} {context.Request.Url}")</message>
        </trace>
    </inbound>
    
    <backend>
        <base />
    </backend>
    
    <outbound>
        <base />
        <cache-store duration="300" />
    </outbound>
    
    <on-error>
        <base />
        <trace source="mcp-gateway" severity="error">
            <message>@($"Error: {context.LastError.Message}")</message>
        </trace>
    </on-error>
</policies>
```

### Step 6: Configure Entra ID App Registration

```powershell
# Create app registration for SRE Agent
az ad app create \
  --display-name "SRE Agent MCP Client" \
  --sign-in-audience AzureADMyOrg

# Create app registration for APIM (resource)
az ad app create \
  --display-name "MCP Gateway API" \
  --sign-in-audience AzureADMyOrg \
  --app-roles '[{
    "allowedMemberTypes": ["Application"],
    "displayName": "MCP Query",
    "id": "$(New-Guid)",
    "isEnabled": true,
    "value": "MCP.Query"
  }]'
```

### Step 7: Configure SRE Agent MCP Connector

To integrate with Azure SRE Agent, configure an MCP connector in the SRE Agent portal:

1. Navigate to your SRE Agent instance: `https://<your-agent>.azuresre.ai`
2. Go to **Connectors** → **Add Connector**
3. Configure the connector:
   - **Name**: `log-analytics-apim-gateway`
   - **Type**: MCP (HTTP Streamable)
   - **URL**: `https://<apim-name>.azure-api.net/log-analytics/mcp/`
   - **Authentication**: OAuth2 or API Key (based on your APIM policy)

> ✅ **Tested**: MCP tools are accessible through the APIM gateway endpoint.

Alternatively, configure via YAML:

```yaml
name: EnterpriseObservabilityAgent
description: Query Azure resources through the enterprise MCP gateway

mcp_tools:
  - LogAnalyticsMCP
  - KubernetesMCP

tool_definitions:
  LogAnalyticsMCP:
    type: mcp
    transport: streamable_http
    # APIM Gateway URL (not direct to MCP server)
    url: https://mcp-gateway.azure-api.net/log-analytics/mcp/
    auth:
      type: oauth2
      tenant_id: ${TENANT_ID}
      client_id: ${SRE_AGENT_CLIENT_ID}
      client_secret: ${SRE_AGENT_CLIENT_SECRET}
      scope: api://${APIM_APP_ID}/.default

  KubernetesMCP:
    type: mcp
    transport: streamable_http
    url: https://mcp-gateway.azure-api.net/kubernetes/mcp/
    auth:
      type: oauth2
      tenant_id: ${TENANT_ID}
      client_id: ${SRE_AGENT_CLIENT_ID}
      client_secret: ${SRE_AGENT_CLIENT_SECRET}
      scope: api://${APIM_APP_ID}/.default
```

---

## 🔄 Multi-MCP Routing

Route to different MCP servers based on path:

```xml
<inbound>
    <choose>
        <when condition="@(context.Request.Url.Path.Contains("/log-analytics/"))">
            <set-backend-service backend-id="log-analytics-mcp-backend" />
        </when>
        <when condition="@(context.Request.Url.Path.Contains("/kubernetes/"))">
            <set-backend-service backend-id="kubernetes-mcp-backend" />
        </when>
        <when condition="@(context.Request.Url.Path.Contains("/cosmos-db/"))">
            <set-backend-service backend-id="cosmos-db-mcp-backend" />
        </when>
        <otherwise>
            <return-response>
                <set-status code="404" reason="MCP Server Not Found" />
            </return-response>
        </otherwise>
    </choose>
</inbound>
```

---

## 📊 Monitoring and Observability

### Application Insights Integration

```powershell
# Create Application Insights
az monitor app-insights component create \
  --app mcp-gateway-insights \
  --location eastus \
  --resource-group apim-mcp-gateway-rg

# Link to APIM
az apim update \
  --name mcp-gateway \
  --resource-group apim-mcp-gateway-rg \
  --set properties.customProperties."Microsoft.WindowsAzure.ApiManagement.Gateway.Reporting.Telemetry.InstrumentationKey"="<instrumentation-key>"
```

### Sample KQL Queries

**Request Volume by MCP Server:**
```kusto
requests
| where cloud_RoleName == "mcp-gateway"
| summarize RequestCount = count() by url, bin(timestamp, 1h)
| render timechart
```

**Error Rate:**
```kusto
requests
| where cloud_RoleName == "mcp-gateway"
| where resultCode >= 400
| summarize ErrorCount = count(), TotalCount = count() by bin(timestamp, 1h)
| extend ErrorRate = ErrorCount * 100.0 / TotalCount
| render timechart
```

**Top Callers:**
```kusto
requests
| where cloud_RoleName == "mcp-gateway"
| extend ClientId = tostring(customDimensions.ClientId)
| summarize RequestCount = count() by ClientId
| top 10 by RequestCount desc
```

---

## 🛡️ Security Comparison

| Feature | API Key Only | OAuth2 + APIM |
|---------|-------------|---------------|
| **Authentication** | Static shared secret | Token-based, per-client identity |
| **Authorization** | All or nothing | Role-based (MCP.Query, MCP.Admin) |
| **Revocation** | Rotate key on all clients | Revoke single client's access |
| **Audit** | Limited | Full request/response logging |
| **Rate Limiting** | None | Per-client quotas |
| **Token Expiry** | Never (until rotated) | Configurable (1 hour default) |

---

## ⚠️ Production Considerations

### APIM Tier Selection

| Tier | Use Case | Cost |
|------|----------|------|
| **Developer** | Dev/test only | ~$50/month |
| **Basic** | Small production workloads | ~$150/month |
| **Standard** | Production with SLA | ~$700/month |
| **Premium** | Multi-region, VNet integration | ~$2,800/month |

> 💡 For VNet-integrated MCP servers, use **Premium** tier with internal VNet mode.

### High Availability

```powershell
# Premium tier with 2 units for HA
az apim update \
  --name mcp-gateway \
  --resource-group apim-mcp-gateway-rg \
  --sku-name Premium \
  --sku-capacity 2
```

### VNet Integration (Premium Only)

```powershell
# Deploy APIM in internal VNet mode
az apim update \
  --name mcp-gateway \
  --resource-group apim-mcp-gateway-rg \
  --virtual-network Internal \
  --virtual-network-type External
```

---

## 🎯 When to Use This Pattern

### ✅ Use APIM as MCP Gateway When:

| Scenario | Why APIM |
|----------|----------|
| **Multiple MCP servers** | Single gateway endpoint for all backends |
| **Enterprise authentication** | OAuth2/Entra ID instead of API keys |
| **Rate limiting required** | Protect backends from overload |
| **Audit requirements** | Full request/response logging |
| **Existing APIM infrastructure** | Leverage existing investment (no new deployment!) |
| **Caching needs** | Reduce backend load with response caching |

### ❌ Consider Alternatives When:

| Scenario | Alternative |
|----------|-------------|
| Single MCP server, simple auth | Direct access with API key |
| Dev/test only | Skip APIM overhead |
| Cost-sensitive | Direct Container Apps access |
| Private VNet requirement | See [Private VNet Observability](../private-vnet-observability/) sample |

---

## 🌐 VNet Integration Options

### Option 1: APIM External Mode (Recommended for Most)

APIM has public IP but connects to VNet backends:

```
Internet ───► APIM (Public IP) ───► VNet ───► MCP Server (Internal) ───► Private Resources
```

### Option 2: APIM Internal Mode (Maximum Security)

APIM only accessible from within VNet:

```
VPN/ExpressRoute ───► VNet ───► APIM (Private IP) ───► MCP Server ───► Private Resources
```

### Option 3: APIM with Private Endpoints

APIM uses Private Link to reach VNet resources:

```
Internet ───► APIM (Public) ───► Private Endpoint ───► VNet ───► Private Resources
```

---

## � True Network Isolation (Premium APIM Required)

> **⚠️ Important Architectural Decision**
>
> The default sample uses an **external Container App** with API key validation. This provides *logical* protection through APIM but the Container App remains publicly accessible (protected by API key).
>
> For **true network isolation** where APIM is the *only* network entry point, you need a more advanced architecture.

### Architecture Comparison

| Aspect | Standard (This Sample) | True Network Isolation |
|--------|------------------------|------------------------|
| **Container App Ingress** | External (public FQDN) | Internal only (private IP) |
| **APIM SKU Required** | Developer (~$50/mo) | **Premium (~$700/mo)** |
| **APIM Network Mode** | No VNet integration | VNet integration (External mode) |
| **Protection Level** | API key validation | Network-level isolation |
| **Cost** | ~$100-150/month total | ~$750-850/month total |

### What's Required for True Network Isolation

To make the Container App **truly internal-only** with APIM as the single entry point:

1. **APIM Premium SKU** - Only Premium supports VNet integration
2. **APIM VNet Integration (External mode)** - APIM gets a public IP but connects to VNet backends
3. **Dedicated APIM Subnet** - A `/24` subnet (e.g., `10.0.3.0/24`) with NSG
4. **Internal Container App** - Set `internal: true` and `external: false`

### Infrastructure Changes for True Network Isolation

**networking.bicep** - Add APIM subnet:
```bicep
// APIM requires a dedicated subnet with NSG
resource apimSubnet 'Microsoft.Network/virtualNetworks/subnets@2023-09-01' = {
  parent: vnet
  name: 'apim-subnet'
  properties: {
    addressPrefix: '10.0.3.0/24'
    networkSecurityGroup: { id: apimNsg.id }
    delegations: []
  }
}

// NSG with required APIM ports (3443, 443, 80)
resource apimNsg 'Microsoft.Network/networkSecurityGroups@2023-09-01' = {
  name: 'apim-nsg-${uniqueString(resourceGroup().id)}'
  location: location
  properties: {
    securityRules: [
      { name: 'Allow-APIM-Management', ... port: '3443' }
      { name: 'Allow-HTTPS', ... port: '443' }
      { name: 'Allow-HTTP', ... port: '80' }
    ]
  }
}
```

**container-apps.bicep** - Make Container App internal:
```bicep
resource containerApp 'Microsoft.App/containerApps@2023-05-01' = {
  properties: {
    configuration: {
      ingress: {
        external: false  // Changed from true
        internal: true   // Added
        targetPort: 8000
      }
    }
    environmentId: containerAppEnvironment.id
  }
}

resource containerAppEnvironment 'Microsoft.App/managedEnvironments@2023-05-01' = {
  properties: {
    vnetConfiguration: {
      internal: true  // Environment is internal
    }
  }
}
```

**apim.bicep** - Add VNet integration:
```bicep
resource apim 'Microsoft.ApiManagement/service@2023-03-01-preview' = {
  sku: {
    name: 'Premium'  // Changed from Developer
    capacity: 1
  }
  properties: {
    virtualNetworkType: 'External'  // Added
    virtualNetworkConfiguration: {
      subnetResourceId: apimSubnetId  // Added
    }
  }
}
```

### Why We Didn't Implement This in the Sample

> 💬 *"Why can't you just use the APIM we already deployed?"*

1. **Cost**: Premium APIM costs ~$700/month vs ~$50/month for Developer tier
2. **Deployment Time**: APIM Premium with VNet integration takes 45-60 minutes to provision
3. **Complexity**: Additional subnets, NSGs, and VNet configuration required
4. **Sample Scope**: This sample demonstrates the APIM gateway pattern, not enterprise VNet architecture

For most development and testing scenarios, the **external Container App with API key validation** provides sufficient protection. The key benefit is that all traffic still flows through APIM, providing:
- Centralized authentication policies
- Rate limiting
- Request/response logging
- Caching and transformation

### When to Use True Network Isolation

| Use Case | Recommendation |
|----------|----------------|
| Dev/Test | External Container App + API key ✅ |
| Production (standard) | External Container App + OAuth2 ✅ |
| Regulated industries (HIPAA, PCI) | True network isolation with Premium APIM |
| Zero-trust architecture | True network isolation with Premium APIM |
| Government/Defense | True network isolation + Private APIM (Internal mode) |

### Architecture Diagram: True Network Isolation

```
┌─────────────────────────────────────────────────────────────────────────────────┐
│                                  Virtual Network (10.0.0.0/16)                   │
│                                                                                  │
│  ┌────────────────────────┐  ┌─────────────────────┐  ┌─────────────────────┐   │
│  │   APIM Subnet          │  │  Container Apps     │  │  Private Endpoints  │   │
│  │   10.0.3.0/24          │  │  Subnet             │  │  Subnet             │   │
│  │                        │  │  10.0.0.0/23        │  │  10.0.2.0/24        │   │
│  │  ┌──────────────────┐  │  │                     │  │                     │   │
│  │  │ APIM Premium     │  │  │  ┌───────────────┐  │  │  ┌───────────────┐  │   │
│  │  │ (VNet Integrated)│──┼──┼─►│ MCP Server    │──┼──┼─►│ Private Link  │  │   │
│  │  │                  │  │  │  │ (internal)    │  │  │  │ to Log        │  │   │
│  │  └────────▲─────────┘  │  │  └───────────────┘  │  │  │ Analytics     │  │   │
│  │           │            │  │                     │  │  └───────────────┘  │   │
│  └───────────┼────────────┘  └─────────────────────┘  └─────────────────────┘   │
│              │                                                                   │
│              │ Public IP (only entry point)                                      │
└──────────────┼───────────────────────────────────────────────────────────────────┘
               │
               ▼
    ┌──────────────────┐
    │   Azure SRE      │
    │   Agent          │
    │   (Internet)     │
    └──────────────────┘

✅ Container App has NO public IP
✅ APIM is the ONLY network entry point
✅ All internal traffic stays in VNet
✅ Private Link to Log Analytics (no public access)
```

---

## 📚 Resources

| Resource | Link |
|----------|------|
| 🔗 Azure API Management | [Documentation](https://docs.microsoft.com/azure/api-management/) |
| 🔐 APIM + Entra ID | [OAuth2 Guide](https://docs.microsoft.com/azure/api-management/api-management-howto-protect-backend-with-aad) |
| 📊 APIM Policies | [Policy Reference](https://docs.microsoft.com/azure/api-management/api-management-policies) |
| 🌐 MCP Specification | [Model Context Protocol](https://modelcontextprotocol.io/) |
| 📦 Log Analytics MCP | [GitHub](https://github.com/BandaruDheeraj/log-analytics-mcp-server) |
| 💰 APIM Pricing | [Azure Pricing Calculator](https://azure.microsoft.com/pricing/details/api-management/) |
| 🔒 APIM VNet Integration | [VNet Documentation](https://docs.microsoft.com/azure/api-management/api-management-using-with-vnet) |

---

## 🎯 Key Takeaways

**� Enterprise-Grade Security Without Code Changes**  
APIM adds OAuth2, rate limiting, and audit logging to your MCP servers without modifying them.

**🔄 Single Gateway for Multiple MCP Servers**  
One APIM endpoint can route to Log Analytics, Kubernetes, Cosmos DB, and other MCP backends.

**📊 Unified Monitoring**  
All requests flow through APIM with full logging to Application Insights.

**⚡ Reuse Existing APIM**  
If you already have APIM deployed, just add the MCP API—no 45-minute deployment wait!

**💰 Consider the Cost**  
APIM Developer tier (~$50/month) is great for testing. Production tiers range from $150-700/month.

---

> 📝 *This blog post demonstrates enterprise patterns for MCP gateway architecture. The specific configurations should be adapted to your organization's security requirements.*

> 💬 *Questions or feedback? Join the discussion on the [Azure SRE Agent community](https://github.com/Azure/sre-agent/discussions).*
```
