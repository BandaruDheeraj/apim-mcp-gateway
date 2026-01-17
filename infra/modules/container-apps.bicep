// Container Apps module for MCP servers
// Deploys Container Apps environment with internal ingress (APIM is the entry point)

@description('Location for the resource')
param location string

@description('Tags for the resource')
param tags object

@description('Environment name')
param environmentName string

@description('Resource token for unique naming')
param resourceToken string

@description('Log Analytics Workspace ID for MCP server to query')
param logAnalyticsWorkspaceId string

@description('Application Insights connection string')
param applicationInsightsConnectionString string

// Log Analytics Workspace for Container Apps logs
resource logAnalytics 'Microsoft.OperationalInsights/workspaces@2023-09-01' = {
  name: 'log-${environmentName}-${resourceToken}'
  location: location
  tags: tags
  properties: {
    sku: {
      name: 'PerGB2018'
    }
    retentionInDays: 30
  }
}

// Container Apps Environment
resource containerAppsEnv 'Microsoft.App/managedEnvironments@2023-11-02-preview' = {
  name: 'cae-${environmentName}-${resourceToken}'
  location: location
  tags: tags
  properties: {
    appLogsConfiguration: {
      destination: 'log-analytics'
      logAnalyticsConfiguration: {
        customerId: logAnalytics.properties.customerId
        sharedKey: logAnalytics.listKeys().primarySharedKey
      }
    }
  }
}

// User-assigned managed identity for MCP server
resource mcpIdentity 'Microsoft.ManagedIdentity/userAssignedIdentities@2023-01-31' = {
  name: 'id-mcp-${environmentName}-${resourceToken}'
  location: location
  tags: tags
}

// Log Analytics MCP Server
resource mcpServer 'Microsoft.App/containerApps@2023-11-02-preview' = {
  name: 'log-analytics-mcp'
  location: location
  tags: union(tags, { 'azd-service-name': 'log-analytics-mcp' })
  identity: {
    type: 'UserAssigned'
    userAssignedIdentities: {
      '${mcpIdentity.id}': {}
    }
  }
  properties: {
    managedEnvironmentId: containerAppsEnv.id
    configuration: {
      ingress: {
        external: true // Changed to external for APIM access; in production use internal + APIM Premium
        targetPort: 8000
        transport: 'http'
        corsPolicy: {
          allowedOrigins: ['*']
          allowedMethods: ['GET', 'POST', 'OPTIONS']
          allowedHeaders: ['*']
        }
      }
      secrets: [
        {
          name: 'api-key'
          value: 'demo-api-key-${resourceToken}' // In production, use Key Vault
        }
      ]
    }
    template: {
      containers: [
        {
          name: 'mcp-server'
          image: 'ghcr.io/bandarudheeraj/log-analytics-mcp:latest'
          resources: {
            cpu: json('0.5')
            memory: '1Gi'
          }
          env: [
            {
              name: 'LOG_ANALYTICS_WORKSPACE_ID'
              value: logAnalyticsWorkspaceId != '' ? logAnalyticsWorkspaceId : logAnalytics.properties.customerId
            }
            {
              name: 'MCP_API_KEY'
              secretRef: 'api-key'
            }
            {
              name: 'AZURE_CLIENT_ID'
              value: mcpIdentity.properties.clientId
            }
            {
              name: 'APPLICATIONINSIGHTS_CONNECTION_STRING'
              value: applicationInsightsConnectionString
            }
          ]
        }
      ]
      scale: {
        minReplicas: 1
        maxReplicas: 3
        rules: [
          {
            name: 'http-scale'
            http: {
              metadata: {
                concurrentRequests: '10'
              }
            }
          }
        ]
      }
    }
  }
}

// Outputs
output mcpServerUrl string = 'https://${mcpServer.properties.configuration.ingress.fqdn}'
output mcpServerName string = mcpServer.name
output containerAppsEnvName string = containerAppsEnv.name
output mcpIdentityPrincipalId string = mcpIdentity.properties.principalId
output logAnalyticsWorkspaceIdOutput string = logAnalytics.properties.customerId
