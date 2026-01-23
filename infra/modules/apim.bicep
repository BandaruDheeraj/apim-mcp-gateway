// Azure API Management module
// Deploys APIM with policies for OAuth2, rate limiting, and caching

@description('Location for the resource')
param location string

@description('Tags for the resource')
param tags object

@description('Environment name')
param environmentName string

@description('Resource token for unique naming')
param resourceToken string

@description('APIM SKU')
@allowed(['Developer', 'Basic', 'Standard', 'Premium'])
param sku string = 'Developer'

@description('Publisher name')
param publisherName string

@description('Publisher email')
param publisherEmail string

@description('Application Insights resource ID')
param applicationInsightsId string

@description('Application Insights instrumentation key')
param applicationInsightsInstrumentationKey string

@description('MCP Server backend URL')
param mcpServerUrl string

// API Management instance
resource apim 'Microsoft.ApiManagement/service@2023-05-01-preview' = {
  name: 'apim-${environmentName}-${resourceToken}'
  location: location
  tags: tags
  sku: {
    name: sku
    capacity: 1
  }
  properties: {
    publisherName: publisherName
    publisherEmail: publisherEmail
  }
}

// Application Insights logger
resource apimLogger 'Microsoft.ApiManagement/service/loggers@2023-05-01-preview' = {
  parent: apim
  name: 'app-insights-logger'
  properties: {
    loggerType: 'applicationInsights'
    resourceId: applicationInsightsId
    credentials: {
      instrumentationKey: applicationInsightsInstrumentationKey
    }
  }
}

// Diagnostic settings
resource apimDiagnostics 'Microsoft.ApiManagement/service/diagnostics@2023-05-01-preview' = {
  parent: apim
  name: 'applicationinsights'
  properties: {
    alwaysLog: 'allErrors'
    loggerId: apimLogger.id
    sampling: {
      samplingType: 'fixed'
      percentage: 100
    }
    frontend: {
      request: {
        headers: []
        body: {
          bytes: 1024
        }
      }
      response: {
        headers: []
        body: {
          bytes: 1024
        }
      }
    }
    backend: {
      request: {
        headers: []
        body: {
          bytes: 1024
        }
      }
      response: {
        headers: []
        body: {
          bytes: 1024
        }
      }
    }
  }
}

// Backend for Log Analytics MCP server
resource mcpBackend 'Microsoft.ApiManagement/service/backends@2023-05-01-preview' = {
  parent: apim
  name: 'log-analytics-mcp'
  properties: {
    url: mcpServerUrl
    protocol: 'http'
    description: 'Log Analytics MCP Server running in Container Apps'
    tls: {
      validateCertificateChain: true
      validateCertificateName: true
    }
  }
}

// Named value for tenant ID (will be updated by post-provision script)
resource tenantIdNamedValue 'Microsoft.ApiManagement/service/namedValues@2023-05-01-preview' = {
  parent: apim
  name: 'TenantId'
  properties: {
    displayName: 'TenantId'
    value: 'UPDATE_WITH_TENANT_ID'
    secret: false
  }
}

// Named value for SRE Agent App ID (will be updated by post-provision script)
resource sreAgentAppIdNamedValue 'Microsoft.ApiManagement/service/namedValues@2023-05-01-preview' = {
  parent: apim
  name: 'SREAgentAppId'
  properties: {
    displayName: 'SREAgentAppId'
    value: 'UPDATE_WITH_APP_ID'
    secret: false
  }
}

// API for Log Analytics MCP
resource logAnalyticsMcpApi 'Microsoft.ApiManagement/service/apis@2023-05-01-preview' = {
  parent: apim
  name: 'log-analytics-mcp'
  properties: {
    displayName: 'Log Analytics MCP'
    path: 'log-analytics'
    protocols: ['https']
    subscriptionRequired: false // Using OAuth2 instead
    serviceUrl: mcpServerUrl
  }
}

// MCP POST operation
resource mcpPostOperation 'Microsoft.ApiManagement/service/apis/operations@2023-05-01-preview' = {
  parent: logAnalyticsMcpApi
  name: 'mcp-post'
  properties: {
    displayName: 'MCP POST'
    method: 'POST'
    urlTemplate: '/mcp/'
    description: 'MCP JSON-RPC endpoint'
  }
}

// MCP GET operation (for SSE)
resource mcpGetOperation 'Microsoft.ApiManagement/service/apis/operations@2023-05-01-preview' = {
  parent: logAnalyticsMcpApi
  name: 'mcp-get'
  properties: {
    displayName: 'MCP GET'
    method: 'GET'
    urlTemplate: '/mcp/'
    description: 'MCP SSE endpoint'
  }
}

// API policy with OAuth2, rate limiting, and caching
resource apiPolicy 'Microsoft.ApiManagement/service/apis/policies@2023-05-01-preview' = {
  parent: logAnalyticsMcpApi
  name: 'policy'
  properties: {
    format: 'xml'
    value: '''
<policies>
    <inbound>
        <base />
        
        <!-- OAuth2 Validation (uncomment after configuring Entra ID) -->
        <!--
        <validate-azure-ad-token tenant-id="{{TenantId}}" failed-validation-httpcode="401">
            <client-application-ids>
                <application-id>{{SREAgentAppId}}</application-id>
            </client-application-ids>
        </validate-azure-ad-token>
        -->
        
        <!-- Rate Limiting: 100 requests per 5 minutes per subscription -->
        <rate-limit calls="100" renewal-period="300" />
        
        <!-- Log request to Application Insights -->
        <trace source="mcp-gateway" severity="information">
            <message>@($"MCP Request: {context.Request.Method} {context.Request.Url}")</message>
        </trace>
        
        <!-- Set backend service -->
        <set-backend-service backend-id="log-analytics-mcp" />
        
        <!-- Cache lookup for GET requests -->
        <cache-lookup vary-by-developer="false" vary-by-developer-groups="false" downstream-caching-type="none" />
    </inbound>
    
    <backend>
        <base />
    </backend>
    
    <outbound>
        <base />
        
        <!-- Cache GET responses for 5 minutes -->
        <cache-store duration="300" />
        
        <!-- Add CORS headers -->
        <set-header name="Access-Control-Allow-Origin" exists-action="override">
            <value>*</value>
        </set-header>
    </outbound>
    
    <on-error>
        <base />
        <trace source="mcp-gateway" severity="error">
            <message>@($"Error: {context.LastError.Message}")</message>
        </trace>
    </on-error>
</policies>
'''
  }
}

// Outputs
output gatewayUrl string = apim.properties.gatewayUrl
output managementUrl string = apim.properties.managementApiUrl
output apimName string = apim.name
