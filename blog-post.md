```markdown
---
title: "[Example Pattern] Enterprise MCP Gateway with Azure API Management"
description: "How to expose MCP servers through Azure API Management for enterprise-grade security, rate limiting, and centralized access control"
author: Azure SRE Agent Team
date: 2025-01-17
tags: [azure, sre-agent, api-management, mcp, security, enterprise, gateway, oauth2, rate-limiting]
---

# Enterprise MCP Gateway with Azure API Management

---

## ⚡ TL;DR

When exposing MCP servers to Azure SRE Agent in enterprise environments, Azure API Management (APIM) provides a **centralized gateway** with OAuth2 authentication, rate limiting, caching, and policy enforcement. This pattern is ideal when you need enterprise-grade access control, multi-MCP routing, or compliance-driven audit trails.

---

## ⚠️ Important: This Is an Example, Not a Prescription

> **🧪 This is a demonstration of what's possible, not necessarily what you should do.**
>
> This sample shows *one way* to add enterprise controls to MCP servers. Your production architecture may look different based on your security requirements, existing API management infrastructure, and operational constraints.
>
> **💰 This sample deploys real Azure resources that cost money:**
>
> | Resource | Estimated Monthly Cost |
> |----------|------------------------|
> | Azure API Management (Developer tier) | ~$50/month |
> | Azure Container Apps (MCP Server) | ~$50-100/month |
> | Azure Container Registry | ~$5/month (Basic tier) |
> | Application Insights | Variable (based on data volume) |
>
> **Remember to run `azd down` when you're done experimenting to avoid ongoing charges.**

---

## 🏢 The Enterprise Security Challenge

When deploying MCP servers in enterprise environments, simple API key authentication isn't enough:

> **🛡️ Security teams say:** *"We need OAuth2 with Entra ID, not just API keys. And we need rate limiting, audit logs, and the ability to revoke access instantly."*

> **📊 Platform teams say:** *"We're deploying 10 different MCP servers. We need one gateway, one auth system, and one place to monitor everything."*

> **⚖️ Compliance teams say:** *"All API calls must be logged. We need to trace who called what, when, and why."*

This creates a real need for an **API gateway** in front of your MCP servers.

---

## 🌉 The Solution: APIM as MCP Gateway

Azure API Management sits in front of your MCP servers and provides:

```
┌─────────────────────────────────────────────────────────────────────────────┐
│                    Azure API Management (Enterprise Gateway)                │
│                                                                             │
│  ┌─────────────────────────────────────────────────────────────────────────┐│
│  │                         APIM Policies                                   ││
│  │                                                                          ││
│  │  • OAuth2 with Entra ID        • Rate limiting (1000 req/hour)         ││
│  │  • JWT validation               • Response caching (5 min TTL)          ││
│  │  • IP allowlisting             • Request/response logging              ││
│  │  • Header transformation       • Quota management                       ││
│  └─────────────────────────────────────────────────────────────────────────┘│
│                                                                             │
│  ┌─────────────────┐  ┌─────────────────┐  ┌─────────────────┐            │
│  │  /log-analytics │  │  /kubernetes    │  │  /cosmos-db     │            │
│  │     /mcp/       │  │     /mcp/       │  │     /mcp/       │            │
│  └────────┬────────┘  └────────┬────────┘  └────────┬────────┘            │
│           │                    │                    │                      │
└───────────┼────────────────────┼────────────────────┼──────────────────────┘
            │                    │                    │
            ▼                    ▼                    ▼
     ┌──────────────┐    ┌──────────────┐    ┌──────────────┐
     │Log Analytics │    │  Kubernetes  │    │  Cosmos DB   │
     │  MCP Server  │    │  MCP Server  │    │  MCP Server  │
     └──────────────┘    └──────────────┘    └──────────────┘
```

### 💡 Key Benefits

| Capability | Without APIM | With APIM |
|------------|-------------|-----------|
| 🔐 **Authentication** | API key per MCP server | Centralized OAuth2/Entra ID |
| 🚦 **Rate Limiting** | None or per-server | Unified quotas across all MCPs |
| 📊 **Monitoring** | Per-server logs | Single Application Insights |
| 🔄 **Caching** | None | Response caching reduces load |
| 📝 **Audit Trail** | Scattered logs | Centralized request/response logs |
| ⚡ **Revocation** | Update each server | Single policy change |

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

### ✅ Use APIM Gateway When:

| Scenario | Why APIM |
|----------|----------|
| Multiple MCP servers | Single entry point, unified auth |
| Enterprise compliance | Full audit trail, OAuth2 |
| Rate limiting required | Built-in throttling |
| Multi-tenant SRE Agent | Per-tenant quotas |
| Need response caching | Reduce backend load |
| Existing APIM infrastructure | Leverage existing investment |

### ❌ Consider Simpler Approaches When:

| Scenario | Alternative |
|----------|-------------|
| Single MCP server | Container Apps with API key |
| Dev/test only | Direct MCP access |
| Cost-sensitive | API key auth is free |
| Low traffic | APIM overhead not justified |

---

## 🔧 Combining with Private Link

For ultimate security, combine APIM with the Private VNet pattern:

```
┌─────────────────────────────────────────────────────────────────────────────┐
│                         Customer VNet                                       │
│                                                                             │
│  ┌─────────────────┐     ┌─────────────────┐     ┌─────────────────┐       │
│  │  APIM (Premium) │────►│   MCP Server    │────►│  Log Analytics  │       │
│  │  Internal Mode  │     │  Container App  │     │  Private Link   │       │
│  └─────────────────┘     └─────────────────┘     └─────────────────┘       │
│           ▲                                                                  │
│           │ Private Endpoint                                                │
└───────────┼─────────────────────────────────────────────────────────────────┘
            │
            │ ExpressRoute / VPN
            ▼
     ┌─────────────┐
     │  SRE Agent  │
     │ (On-prem)   │
     └─────────────┘
```

This provides:
- **Zero public internet exposure** for APIM
- **Private Link** for Log Analytics
- **ExpressRoute/VPN** for SRE Agent connectivity
- **Full policy enforcement** at APIM layer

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

**🏢 Enterprise-Grade Security**  
APIM provides OAuth2, rate limiting, and full audit trails—critical for enterprise deployments.

**📊 Centralized Management**  
One gateway for all MCP servers means one place to monitor, one place to set policies, and one place to revoke access.

**🔄 Multi-MCP Routing**  
Route to different MCP servers (Log Analytics, Kubernetes, Cosmos DB) through a single gateway URL.

**💰 Cost Consideration**  
APIM adds cost (~$50-700/month depending on tier). Justify with enterprise requirements.

**🔐 Combine with Private Link**  
For maximum security, use APIM Premium with VNet integration and Private Link backends.

---

> 📝 *This blog post demonstrates enterprise patterns for MCP gateway architecture. The specific configurations should be adapted to your organization's security requirements and existing infrastructure.*

> 💬 *Questions or feedback? Join the discussion on the [Azure SRE Agent community](https://github.com/Azure/sre-agent/discussions).*
```
