// Main Bicep template for APIM MCP Gateway sample
// Deploys: APIM, Container Apps, Private Log Analytics
// 
// CORE VALUE PROPOSITION:
// - Log Analytics workspace is PRIVATE (no public access for query)
// - SRE Agent CANNOT query Log Analytics directly via CLI skills
// - MCP Server has managed identity with Reader role on Log Analytics
// - MCP Server CAN query Log Analytics (it runs in Azure with the right identity)
// - APIM provides secure, policy-controlled access to the MCP Server
// - This demonstrates how SRE Agent can access locked-down resources via MCP bridge

targetScope = 'subscription'

@minLength(1)
@maxLength(64)
@description('Name of the environment (e.g., dev, staging, prod)')
param environmentName string

@minLength(1)
@description('Primary location for all resources')
param location string

@description('APIM SKU')
@allowed(['Developer', 'Basic', 'Standard', 'Premium'])
param apimSku string = 'Developer'

@description('Publisher name for APIM')
param publisherName string = 'Contoso'

@description('Publisher email for APIM')
param publisherEmail string = 'admin@contoso.com'

@description('Log Analytics Workspace ID for MCP server')
param logAnalyticsWorkspaceId string = ''

@description('Azure Container Registry login server')
param acrLoginServer string = 'sreagentmcpacr.azurecr.io'

@description('Azure Container Registry username')
@secure()
param acrUsername string

@description('Azure Container Registry password')
@secure()
param acrPassword string

// Generate unique suffix for globally unique names
var resourceToken = toLower(uniqueString(subscription().id, environmentName, location))
var tags = { 'azd-env-name': environmentName }

// Resource Group
resource rg 'Microsoft.Resources/resourceGroups@2022-09-01' = {
  name: 'rg-${environmentName}'
  location: location
  tags: tags
}

// Networking - VNet with Private Link infrastructure
// This creates:
// - VNet with subnets for Container Apps and Private Endpoints
// - Azure Monitor Private Link Scope (AMPLS)
// - Private DNS Zones for Log Analytics endpoints
// - Private Endpoint for AMPLS
module networking './modules/networking.bicep' = {
  name: 'networking'
  scope: rg
  params: {
    location: location
    tags: tags
    environmentName: environmentName
    resourceToken: resourceToken
  }
}

// Application Insights for monitoring
module monitoring './modules/monitoring.bicep' = {
  name: 'monitoring'
  scope: rg
  params: {
    location: location
    tags: tags
    environmentName: environmentName
  }
}

// Container Apps Environment with private Log Analytics workspace
// The Log Analytics workspace has publicNetworkAccessForQuery: 'Disabled'
// This means Azure CLI and Azure Portal CANNOT query it directly
// The Container Apps Environment is VNet-integrated and can reach Log Analytics via Private Link
module containerApps './modules/container-apps.bicep' = {
  name: 'container-apps'
  scope: rg
  params: {
    location: location
    tags: tags
    environmentName: environmentName
    resourceToken: resourceToken
    logAnalyticsWorkspaceId: logAnalyticsWorkspaceId
    applicationInsightsConnectionString: monitoring.outputs.applicationInsightsConnectionString
    acrLoginServer: acrLoginServer
    acrUsername: acrUsername
    acrPassword: acrPassword
    containerAppsSubnetId: networking.outputs.containerAppsSubnetId
    amplsId: networking.outputs.amplsId
  }
}

// Azure API Management (secure gateway to MCP Server)
module apim './modules/apim.bicep' = {
  name: 'apim'
  scope: rg
  params: {
    location: location
    tags: tags
    environmentName: environmentName
    resourceToken: resourceToken
    sku: apimSku
    publisherName: publisherName
    publisherEmail: publisherEmail
    applicationInsightsId: monitoring.outputs.applicationInsightsId
    applicationInsightsInstrumentationKey: monitoring.outputs.applicationInsightsInstrumentationKey
    mcpServerUrl: containerApps.outputs.mcpServerUrl
  }
}

// Outputs for azd
output AZURE_LOCATION string = location
output AZURE_TENANT_ID string = tenant().tenantId
output APIM_GATEWAY_URL string = apim.outputs.gatewayUrl
output APIM_MANAGEMENT_URL string = apim.outputs.managementUrl
output MCP_SERVER_URL string = containerApps.outputs.mcpServerUrl
output LOG_ANALYTICS_WORKSPACE_ID string = containerApps.outputs.logAnalyticsWorkspaceIdOutput
output LOG_ANALYTICS_WORKSPACE_NAME string = containerApps.outputs.logAnalyticsWorkspaceName
output APPLICATION_INSIGHTS_NAME string = monitoring.outputs.applicationInsightsName
output RESOURCE_TOKEN string = resourceToken
output VNET_NAME string = networking.outputs.vnetName
output AMPLS_NAME string = networking.outputs.amplsName
