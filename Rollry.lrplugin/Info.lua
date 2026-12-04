--[[----------------------------------------------------------------------------
Rollry Client Gallery — Adobe Lightroom Classic Publish Service Plugin
https://rollry.com

Publishes photographs directly from Adobe Lightroom Classic to Rollry
Client Galleries using a scoped Studio API key (`rr_live_...`) and direct
signed PUT uploads to Cloudflare R2 via Rollry's Media Worker.
------------------------------------------------------------------------------]]

return {
	LrSdkVersion = 6.0,
	LrSdkMinimumVersion = 6.0,

	LrToolkitIdentifier = "com.rollry.lightroom.publish",
	LrPluginName = "Rollry Client Gallery",
	LrPluginInfoUrl = "https://rollry.com/dashboard/collections/integrations",

	LrExportServiceProvider = {
		title = "Rollry Client Gallery",
		file = "RollryPublishServiceProvider.lua",
	},

	VERSION = {
		major = 1,
		minor = 0,
		revision = 0,
		build = 1,
	},
}
