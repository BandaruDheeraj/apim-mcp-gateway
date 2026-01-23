// Container Apps module for MCP servers
// PRIVATE LOG ANALYTICS CONFIGURATION:
// - Log Analytics workspace has NO PUBLIC ACCESS (private endpoints only)
// - Container Apps Environment is VNet-integrated
// - Container Apps can reach Log Analytics via Private Link (AMPLS)
// - MCP Server runs in Container Apps with managed identity + network access
// - MCP Server CAN query Log Analytics (has Reader role AND network path)
// - Direct queries from outside VNet FAIL (no public access)
// - This demonstrates the value prop: MCP server bridges private resources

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

@description('Azure Container Registry login server')
param acrLoginServer string = 'sreagentmcpacr.azurecr.io'

@description('Azure Container Registry username')
@secure()
param acrUsername string

@description('Azure Container Registry password')
@secure()
param acrPassword string

@description('Subnet ID for Container Apps Environment VNet integration')
param containerAppsSubnetId string

@description('Azure Monitor Private Link Scope ID for connecting Log Analytics')
param amplsId string

// Log Analytics Workspace for Container Apps logs
// VALUE PROPOSITION DEMONSTRATION:
// - PUBLIC QUERY ACCESS IS DISABLED - only Private Link can query
// - The workspace is connected to AMPLS (Azure Monitor Private Link Scope)
// - The MCP Server's managed identity has Log Analytics Reader role
// - The MCP Server runs in VNet that has Private Endpoint to AMPLS
// - Users/CLI outside the VNet CANNOT query this workspace
// - This demonstrates how MCP servers can bridge access to restricted resources
resource logAnalytics 'Microsoft.OperationalInsights/workspaces@2023-09-01' = {
  name: 'log-${environmentName}-${resourceToken}'
  location: location
  tags: tags
  properties: {
    sku: {
      name: 'PerGB2018'
    }
    retentionInDays: 30
    // CRITICAL: Public query access is DISABLED
    // Only resources with Private Link access can query
    publicNetworkAccessForIngestion: 'Enabled'  // Allow ingestion from anywhere for demo
    publicNetworkAccessForQuery: 'Disabled'     // BLOCK all public queries
  }
}

// Connect Log Analytics workspace to Azure Monitor Private Link Scope
// This enables private query access from the VNet
resource amplsScopedResource 'microsoft.insights/privateLinkScopes/scopedResources@2021-07-01-preview' = {
  name: '${split(amplsId, '/')[8]}/log-analytics-link'
  properties: {
    linkedResourceId: logAnalytics.id
  }
}

// Container Apps Environment - VNet-integrated for Private Link access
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
    // VNet integration - this is CRITICAL for Private Link access
    vnetConfiguration: {
      infrastructureSubnetId: containerAppsSubnetId
      internal: false  // External for APIM access (APIM is not VNet-integrated)
    }
    workloadProfiles: [
      {
        name: 'Consumption'
        workloadProfileType: 'Consumption'
      }
    ]
  }
  dependsOn: [
    amplsScopedResource  // Ensure AMPLS is configured before Container Apps tries to use it
  ]
}

// User-assigned managed identity for MCP server
resource mcpIdentity 'Microsoft.ManagedIdentity/userAssignedIdentities@2023-01-31' = {
  name: 'id-mcp-${environmentName}-${resourceToken}'
  location: location
  tags: tags
}

// Grant Log Analytics Reader role to the MCP server's managed identity
// This allows the MCP server to query the private Log Analytics workspace
// The role ID 73c42c96-874c-492b-b04d-ab87d138a893 is the built-in Log Analytics Reader role
resource logAnalyticsReaderRoleAssignment 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(logAnalytics.id, mcpIdentity.id, 'Log Analytics Reader')
  scope: logAnalytics
  properties: {
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', '73c42c96-874c-492b-b04d-ab87d138a893')
    principalId: mcpIdentity.properties.principalId
    principalType: 'ServicePrincipal'
  }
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
        // External ingress - protected by API key validation in MCP server
        // APIM is the recommended entry point (centralized auth, rate limiting)
        external: true
        targetPort: 8000
        transport: 'http'
        corsPolicy: {
          allowedOrigins: ['*']
          allowedMethods: ['GET', 'POST', 'OPTIONS']
          allowedHeaders: ['*']
        }
      }
      registries: [
        {
          server: acrLoginServer
          username: acrUsername
          passwordSecretRef: 'acr-password'
        }
      ]
      secrets: [
        {
          name: 'api-key'
          #disable-next-line secure-secrets-in-params // Demo sample, use Key Vault in production
          value: 'demo-api-key-${resourceToken}'
        }
        {
          name: 'acr-password'
          value: acrPassword
        }
      ]
    }
    template: {
      containers: [
        {
          name: 'mcp-server'
          image: '${acrLoginServer}/log-analytics-mcp:latest'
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
output mcpIdentityClientId string = mcpIdentity.properties.clientId
output logAnalyticsWorkspaceIdOutput string = logAnalytics.properties.customerId
output logAnalyticsWorkspaceName string = logAnalytics.name
output logAnalyticsResourceId string = logAnalytics.id
