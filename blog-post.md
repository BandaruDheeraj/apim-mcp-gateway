```markdown
---
title: "[Example Pattern] Debug Private VNet Resources with Azure API Management + SRE Agent"
description: "How to use Azure API Management as a secure bridge to debug and query resources protected by private VNets with Azure SRE Agent"
author: Azure SRE Agent Team
date: 2025-01-17
tags: [azure, sre-agent, api-management, mcp, vnet, private-link, networking, debugging]
---

# Debug Private VNet Resources with Azure API Management

---

## ⚡ TL;DR

Your databases, APIs, and services are locked inside a private VNet—**as they should be**. But when something breaks, how do you debug them with Azure SRE Agent? By using **Azure API Management with VNet integration**, you create a secure bridge that lets SRE Agent query your private resources without exposing them to the public internet.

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

## 🔒 The Private VNet Challenge

Enterprise workloads run inside private VNets for good reason—security, compliance, and isolation. But this creates a debugging challenge:

> **🔐 Security teams say:** *"Our databases must stay in private VNets. No public endpoints. Period."*

> **🔧 SRE teams say:** *"When the app is down at 2 AM, I need to query logs and check database connectivity—but I can't reach anything from my laptop."*

> **🤖 AI Agent reality:** *"Azure SRE Agent runs in the cloud and needs a way to reach your private resources to help debug issues."*

This creates a real need for a **secure bridge** between SRE Agent and your private VNet.

---

## 🌉 The Solution: APIM as a Secure Bridge to Private VNets

Azure API Management can be **VNet-integrated**, meaning it can reach resources inside your private network while still exposing a public endpoint for SRE Agent:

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

| Challenge | Without APIM Bridge | With APIM Bridge |
|-----------|--------------------|-----------------|
| 🔒 **Private Resources** | No access from SRE Agent | Full access via secure gateway |
| 🌐 **Network Topology** | Need VPN/ExpressRoute | Public APIM endpoint works |
| 🔐 **Security Posture** | Expose resources publicly? | Resources stay private |
| 📊 **Debugging at 2 AM** | "Can't reach the database" | "Let me query that for you" |
| 🛡️ **Compliance** | Risk of exposure | Controlled, audited access |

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
    <!-- 1000 requests per hour per subscription -->
    <rate-limit-by-key 
        calls="1000" 
        renewal-period="3600" 
        counter-key="@(context.Subscription.Id)" />
    
    <!-- 10 concurrent calls max -->
    <rate-limit calls="10" renewal-period="1" />
</inbound>
```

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

```xml
<inbound>
    <cache-lookup vary-by-developer="false" vary-by-developer-groups="false">
        <vary-by-header>Accept</vary-by-header>
        <vary-by-query-parameter>timespan</vary-by-query-parameter>
    </cache-lookup>
</inbound>

<outbound>
    <!-- Cache for 5 minutes -->
    <cache-store duration="300" />
</outbound>
```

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

### Step 2: Deploy MCP Server Backend

```powershell
# Create Container Apps environment
az containerapp env create \
  --name mcp-servers-env \
  --resource-group apim-mcp-gateway-rg \
  --location eastus

# Deploy Log Analytics MCP Server
az containerapp create \
  --name log-analytics-mcp \
  --resource-group apim-mcp-gateway-rg \
  --environment mcp-servers-env \
  --image ghcr.io/bandarudheeraj/log-analytics-mcp:latest \
  --target-port 8000 \
  --ingress internal \  # Internal only - APIM will be the public entry point
  --env-vars "LOG_ANALYTICS_WORKSPACE_ID=your-workspace-id"
```

### Step 3: Configure APIM API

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

### Step 4: Apply Security Policies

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
        
        <!-- Rate Limiting -->
        <rate-limit-by-key calls="1000" renewal-period="3600" 
            counter-key="@(context.Subscription.Id)" />
        
        <!-- Caching -->
        <cache-lookup vary-by-developer="false" />
        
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

### Step 5: Configure Entra ID App Registration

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

### Step 6: Configure SRE Agent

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

### ✅ Use APIM as VNet Bridge When:

| Scenario | Why APIM |
|----------|----------|
| **Resources in private VNet** | APIM bridges public SRE Agent to private resources |
| **No VPN/ExpressRoute** | Public APIM endpoint avoids complex networking |
| **Multiple private backends** | Single entry point to many internal services |
| **Enterprise compliance** | Full audit trail, OAuth2, controlled access |
| **Existing APIM infrastructure** | Leverage existing investment |
| **Need security controls** | Rate limiting, IP filtering, request logging |

### ❌ Consider Alternatives When:

| Scenario | Alternative |
|----------|-------------|
| Resources publicly accessible | Direct MCP server access |
| Already have ExpressRoute/VPN | Deploy MCP server privately, SRE Agent connects via VPN |
| Dev/test only | Skip APIM, use public ingress on MCP server |
| Cost-sensitive | VPN to private resources is often cheaper |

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

## 📚 Resources

| Resource | Link |
|----------|------|
| 🔗 Azure API Management | [Documentation](https://docs.microsoft.com/azure/api-management/) |
| 🔐 APIM + Entra ID | [OAuth2 Guide](https://docs.microsoft.com/azure/api-management/api-management-howto-protect-backend-with-aad) |
| 📊 APIM Policies | [Policy Reference](https://docs.microsoft.com/azure/api-management/api-management-policies) |
| 🌐 MCP Specification | [Model Context Protocol](https://modelcontextprotocol.io/) |
| 📦 Log Analytics MCP | [GitHub](https://github.com/BandaruDheeraj/log-analytics-mcp-server) |

---

## 🎯 Key Takeaways

**🔒 Access Private Resources Without Exposing Them**  
APIM acts as a secure bridge—SRE Agent gets a public endpoint while your resources stay safely inside the VNet.

**🌐 No VPN Required**  
Skip complex VPN/ExpressRoute setup. APIM's public endpoint handles the connectivity while maintaining security.

**🛡️ Security Controls Included**  
You also get OAuth2 authentication, rate limiting, and full audit trails as a bonus.

**📊 Debug at 2 AM**  
When incidents happen, SRE Agent can immediately help query logs, check database connectivity, and diagnose issues in your private infrastructure.

**💰 Consider the Cost**  
APIM Premium tier (~$2,800/month) is required for full VNet integration. Evaluate whether this pattern or VPN/ExpressRoute is more cost-effective for your scenario.

---

> 📝 *This blog post demonstrates enterprise patterns for MCP gateway architecture. The specific configurations should be adapted to your organization's security requirements and existing infrastructure.*

> 💬 *Questions or feedback? Join the discussion on the [Azure SRE Agent community](https://github.com/Azure/sre-agent/discussions).*
```
