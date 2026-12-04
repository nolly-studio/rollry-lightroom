--[[----------------------------------------------------------------------------
RollryPublishServiceProvider.lua — Adobe Lightroom Classic Publish Service
------------------------------------------------------------------------------]]

local LrDialogs = import "LrDialogs"
local LrFileUtils = import "LrFileUtils"
local LrPathUtils = import "LrPathUtils"
local LrTasks = import "LrTasks"
local LrView = import "LrView"

local RollryAPI = require "RollryAPI"

local bind = LrView.bind

local publishServiceProvider = {
	supportsIncrementalPublish = "only",
	canExportVideo = false,
	allowFileFormats = { "JPEG" },
	allowColorSpaces = { "sRGB" },

	exportPresetFields = {
		{ key = "apiBaseUrl", default = "https://rollry.com" },
		{ key = "apiKey", default = "" },
		{ key = "defaultCollectionId", default = "" },
		{ key = "defaultSetTitle", default = "Highlights" },
		{ key = "connectionStatus", default = "Not tested yet" },
	},

	small_icon = nil,
}

function publishServiceProvider.getCollectionBehaviorInfo()
	return {
		defaultCollectionName = "Highlights",
		defaultCollectionCanBeDeleted = true,
		canAddCollection = true,
		maxCollectionSetDepth = 1,
	}
end

function publishServiceProvider.sectionsForTopOfDialog(f, propertyTable)
	return {
		{
			title = "Rollry Studio Connection",
			synopsis = bind { key = "connectionStatus", object = propertyTable },

			f:row {
				f:static_text {
					title = "Server URL:",
					alignment = "right",
					width = LrView.share "label_width",
				},
				f:edit_field {
					value = bind "apiBaseUrl",
					width_in_chars = 36,
					immediate = true,
				},
			},

			f:row {
				f:static_text {
					title = "Studio API Key:",
					alignment = "right",
					width = LrView.share "label_width",
				},
				f:password_field {
					value = bind "apiKey",
					width_in_chars = 36,
					immediate = true,
				},
			},

			f:row {
				f:static_text {
					title = "Collection ID (optional):",
					alignment = "right",
					width = LrView.share "label_width",
				},
				f:edit_field {
					value = bind "defaultCollectionId",
					width_in_chars = 36,
					tooltip = "Leave blank to match or auto-create a Rollry collection from each Published Collection name.",
				},
			},

			f:row {
				f:static_text {
					title = "Default Set Name:",
					alignment = "right",
					width = LrView.share "label_width",
				},
				f:edit_field {
					value = bind "defaultSetTitle",
					width_in_chars = 24,
				},
			},

			f:row {
				f:static_text {
					title = "Status:",
					alignment = "right",
					width = LrView.share "label_width",
				},
				f:static_text {
					title = bind "connectionStatus",
					fill_horizontal = 1,
				},
				f:push_button {
					title = "Test Connection",
					action = function()
						LrTasks.startAsyncTask(function()
							propertyTable.connectionStatus = "Connecting to Rollry..."
							local collections, err = RollryAPI.listCollections(
								propertyTable.apiBaseUrl,
								propertyTable.apiKey
							)
							if not collections then
								propertyTable.connectionStatus = "Connection failed: " .. tostring(err)
								LrDialogs.message("Rollry Connection Failed", tostring(err), "critical")
								return
							end
							propertyTable.connectionStatus =
								"Connected (" .. tostring(#collections) .. " collections found)"
							LrDialogs.message(
								"Rollry Connected",
								"Authenticated successfully. Found "
									.. tostring(#collections)
									.. " collection(s) in your studio.",
								"info"
							)
						end)
					end,
				},
			},
		},
	}
end

local function resolveTargetCollectionId(exportSettings, publishedCollection)
	local explicitId = tostring(exportSettings.defaultCollectionId or ""):gsub("^%s+", ""):gsub("%s+$", "")
	if explicitId ~= "" then
		return explicitId, nil
	end

	local remoteId = publishedCollection and publishedCollection:getRemoteId()
	if remoteId and remoteId ~= "" then
		return remoteId, nil
	end

	local colName = (publishedCollection and publishedCollection:getName()) or "Lightroom Gallery"
	local existing, listErr = RollryAPI.listCollections(exportSettings.apiBaseUrl, exportSettings.apiKey)
	if not existing then
		return nil, listErr
	end

	for _, col in ipairs(existing) do
		if type(col.title) == "string" and col.title:lower() == colName:lower() then
			if publishedCollection then
				publishedCollection.catalog:withWriteAccessDo("Record Rollry Collection ID", function()
					publishedCollection:setRemoteId(col.id)
					if col.galleryUrl then
						publishedCollection:setRemoteUrl(col.galleryUrl)
					end
				end)
			end
			return col.id, nil
		end
	end

	local created, createErr = RollryAPI.createCollection(exportSettings.apiBaseUrl, exportSettings.apiKey, colName)
	if not created then
		return nil, createErr
	end

	if publishedCollection then
		publishedCollection.catalog:withWriteAccessDo("Record Rollry Collection ID", function()
			publishedCollection:setRemoteId(created.id)
			if created.galleryUrl then
				publishedCollection:setRemoteUrl(created.galleryUrl)
			end
		end)
	end

	return created.id, nil
end

function publishServiceProvider.processRenderedPhotos(functionContext, exportContext)
	local exportSession = exportContext.exportSession
	local exportSettings = assert(exportContext.propertyTable)
	local publishedCollection = exportContext.publishedCollection

	if tostring(exportSettings.apiKey or "") == "" then
		LrDialogs.message(
			"Rollry API Key Missing",
			"Open Publish Service settings and enter your Rollry Studio API Key (rr_live_...).",
			"critical"
		)
		return
	end

	local collectionId, resolveErr = resolveTargetCollectionId(exportSettings, publishedCollection)
	if not collectionId then
		LrDialogs.message("Rollry Publish Error", tostring(resolveErr), "critical")
		return
	end

	local setTitle = tostring(exportSettings.defaultSetTitle or "Highlights"):gsub("^%s+", ""):gsub("%s+$", "")
	if setTitle == "" then
		setTitle = "Highlights"
	end

	local nPhotos = exportSession:countRenditions()
	local progressScope = exportContext:configureProgress {
		title = "Publishing " .. tostring(nPhotos) .. " photo(s) to Rollry",
	}

	for i, rendition in exportContext:renditions { stopIfCanceled = true } do
		progressScope:setPortionComplete(i - 1, nPhotos)
		local success, pathOrMessage = rendition:waitForRender()
		if success then
			local filename = LrPathUtils.leafName(pathOrMessage)
			local dimensions = rendition.photo:getFormattedMetadata("croppedDimensions")
			local width, height = nil, nil
			if type(dimensions) == "string" then
				local w, h = dimensions:match("(%d+)%s*x%s*(%d+)")
				width = tonumber(w)
				height = tonumber(h)
			end

			local photoRecord, uploadErr = RollryAPI.publishRenderedFile(
				exportSettings.apiBaseUrl,
				exportSettings.apiKey,
				collectionId,
				setTitle,
				pathOrMessage,
				filename,
				width,
				height
			)

			LrFileUtils.delete(pathOrMessage)

			if photoRecord and photoRecord.id then
				rendition:recordPublishedPhotoId(tostring(collectionId) .. "::" .. tostring(photoRecord.id))
				if photoRecord.remoteUrl then
					rendition:recordPublishedPhotoUrl(photoRecord.remoteUrl)
				end
			else
				rendition:uploadFailed(uploadErr or "Failed to upload photo to Rollry")
			end
		end
		progressScope:setPortionComplete(i, nPhotos)
	end
end

function publishServiceProvider.deletePhotosFromPublishedCollection(publishSettings, arrayOfPhotoIds, deletedCallback)
	for _, remoteKey in ipairs(arrayOfPhotoIds) do
		local collectionId, photoId = tostring(remoteKey):match("^([^:]+)::(.+)$")
		if collectionId and photoId then
			local ok = RollryAPI.deletePhoto(
				publishSettings.apiBaseUrl,
				publishSettings.apiKey,
				collectionId,
				photoId
			)
			if ok then
				deletedCallback(remoteKey)
			end
		else
			deletedCallback(remoteKey)
		end
	end
end

return publishServiceProvider
