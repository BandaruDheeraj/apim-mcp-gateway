// Main Bicep template for APIM MCP Gateway sample
// Deploys: APIM, Container Apps, Application Insights, Entra ID configuration

targetScope = 'subscription'

@minLength(1)
@maxLength(64)
@description('Name of the environment (e.g., dev, staging, prod)')
param environmentName string

@minLength(1)
@description('Primary location for all resources')
param location string

@description('APIM SKU (Developer for testing, Standard for production)')
@allowed(['Developer', 'Basic', 'Standard', 'Premium'])
param apimSku string = 'Developer'

@description('Publisher name for APIM')
param publisherName string = 'Contoso'

@description('Publisher email for APIM')
param publisherEmail string = 'admin@contoso.com'

@description('Log Analytics Workspace ID for MCP server')
param logAnalyticsWorkspaceId string = ''

// Generate unique suffix for globally unique names
var resourceToken = toLower(uniqueString(subscription().id, environmentName, location))
var tags = { 'azd-env-name': environmentName }

// Resource Group
resource rg 'Microsoft.Resources/resourceGroups@2022-09-01' = {
  name: 'rg-${environmentName}'
  location: location
  tags: tags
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

// Container Apps Environment for MCP servers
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
  }
}

// Azure API Management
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
output APPLICATION_INSIGHTS_NAME string = monitoring.outputs.applicationInsightsName
