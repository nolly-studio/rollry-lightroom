--[[----------------------------------------------------------------------------
RollryAPI.lua — Rollry REST + Signed Cloudflare Media Worker client for LrC
------------------------------------------------------------------------------]]

local LrHttp = import "LrHttp"
local LrFileUtils = import "LrFileUtils"
local RollryJSON = require "RollryJSON"

local RollryAPI = {}

local function normalizeBaseUrl(baseUrl)
	local trimmed = tostring(baseUrl or "https://rollry.com"):gsub("^%s+", ""):gsub("%s+$", "")
	trimmed = trimmed:gsub("/+$", "")
	if trimmed == "" then
		return "https://rollry.com"
	end
	return trimmed
end

local function authHeaders(apiKey, includeJson)
	local headers = {
		{ field = "Authorization", value = "Bearer " .. tostring(apiKey or "") },
		{ field = "Accept", value = "application/json" },
	}
	if includeJson then
		headers[#headers + 1] = { field = "Content-Type", value = "application/json" }
	end
	return headers
end

local function statusFromHeaders(headers)
	if type(headers) == "table" and headers.status then
		return tonumber(headers.status) or 0
	end
	return 0
end

local function parseErrorMessage(body, fallback)
	local decoded = RollryJSON.decode(body)
	if type(decoded) == "table" and type(decoded.error) == "string" then
		return decoded.error
	end
	return fallback
end

function RollryAPI.listCollections(baseUrl, apiKey)
	local url = normalizeBaseUrl(baseUrl) .. "/api/v1/collections?limit=100"
	local body, headers = LrHttp.get(url, authHeaders(apiKey, false))
	local status = statusFromHeaders(headers)
	if status < 200 or status >= 300 then
		return nil, parseErrorMessage(body, "Could not list collections (HTTP " .. tostring(status) .. ")")
	end
	local decoded = RollryJSON.decode(body)
	if type(decoded) ~= "table" or type(decoded.collections) ~= "table" then
		return nil, "Unexpected response from Rollry API"
	end
	return decoded.collections, nil
end

function RollryAPI.createCollection(baseUrl, apiKey, title)
	local url = normalizeBaseUrl(baseUrl) .. "/api/v1/collections"
	local payload = RollryJSON.encode({
		title = title,
		status = "published",
	})
	local body, headers = LrHttp.post(url, payload, authHeaders(apiKey, true), "POST")
	local status = statusFromHeaders(headers)
	if status < 200 or status >= 300 then
		return nil, parseErrorMessage(body, "Could not create collection (HTTP " .. tostring(status) .. ")")
	end
	local decoded = RollryJSON.decode(body)
	if type(decoded) ~= "table" or type(decoded.collection) ~= "table" then
		return nil, "Unexpected create collection response"
	end
	return decoded.collection, nil
end

function RollryAPI.presignUpload(baseUrl, apiKey, collectionId, params)
	local url =
		normalizeBaseUrl(baseUrl) .. "/api/studio/collections/" .. tostring(collectionId) .. "/lightroom/presign"
	local payload = RollryJSON.encode({
		setId = params.setId,
		setTitle = params.setTitle,
		filename = params.filename,
		originalSizeBytes = params.originalSizeBytes,
		originalContentType = params.contentType or "image/jpeg",
	})
	local body, headers = LrHttp.post(url, payload, authHeaders(apiKey, true), "POST")
	local status = statusFromHeaders(headers)
	if status < 200 or status >= 300 then
		return nil, parseErrorMessage(body, "Could not presign upload (HTTP " .. tostring(status) .. ")")
	end
	local decoded = RollryJSON.decode(body)
	if type(decoded) ~= "table" or type(decoded.uploadUrls) ~= "table" then
		return nil, "Invalid presign response from Rollry"
	end
	return decoded, nil
end

function RollryAPI.putSignedFile(signedUrl, fileBytes, contentType)
	local headers = {
		{ field = "Content-Type", value = contentType or "image/jpeg" },
		{ field = "Content-Length", value = tostring(#fileBytes) },
	}
	local body, respHeaders = LrHttp.post(signedUrl, fileBytes, headers, "PUT")
	local status = statusFromHeaders(respHeaders)
	if status < 200 or status >= 300 then
		return false, parseErrorMessage(body, "Media Worker upload failed (HTTP " .. tostring(status) .. ")")
	end
	return true, nil
end

function RollryAPI.completeUpload(baseUrl, apiKey, collectionId, params)
	local url =
		normalizeBaseUrl(baseUrl) .. "/api/studio/collections/" .. tostring(collectionId) .. "/lightroom/complete"
	local payload = RollryJSON.encode(params)
	local body, headers = LrHttp.post(url, payload, authHeaders(apiKey, true), "POST")
	local status = statusFromHeaders(headers)
	if status < 200 or status >= 300 then
		return nil, parseErrorMessage(body, "Could not finalize photo (HTTP " .. tostring(status) .. ")")
	end
	local decoded = RollryJSON.decode(body)
	if type(decoded) ~= "table" or type(decoded.photo) ~= "table" then
		return nil, "Invalid finalize response from Rollry"
	end
	return decoded.photo, nil
end

function RollryAPI.deletePhoto(baseUrl, apiKey, collectionId, photoId)
	local url =
		normalizeBaseUrl(baseUrl)
		.. "/api/studio/collections/"
		.. tostring(collectionId)
		.. "/lightroom/photos/"
		.. tostring(photoId)
	local body, headers = LrHttp.post(url, "", authHeaders(apiKey, false), "DELETE")
	local status = statusFromHeaders(headers)
	if status < 200 or status >= 300 then
		return false, parseErrorMessage(body, "Could not delete remote photo (HTTP " .. tostring(status) .. ")")
	end
	return true, nil
end

function RollryAPI.publishRenderedFile(baseUrl, apiKey, collectionId, setTitle, filePath, filename, width, height)
	local fileBytes = LrFileUtils.readFile(filePath)
	if not fileBytes or #fileBytes == 0 then
		return nil, "Rendered image file could not be read: " .. tostring(filePath)
	end

	local contentType = "image/jpeg"
	if filename:lower():match("%.png$") then
		contentType = "image/png"
	elseif filename:lower():match("%.webp$") then
		contentType = "image/webp"
	end

	local presigned, presignErr = RollryAPI.presignUpload(baseUrl, apiKey, collectionId, {
		setTitle = setTitle,
		filename = filename,
		originalSizeBytes = #fileBytes,
		contentType = contentType,
	})
	if not presigned then
		return nil, presignErr
	end

	local targets = {
		presigned.uploadUrls.original,
		presigned.uploadUrls.web,
		presigned.uploadUrls.thumb,
		presigned.uploadUrls.webWm,
		presigned.uploadUrls.thumbWm,
	}

	local uploadedCount = 0
	for _, signedUrl in ipairs(targets) do
		if type(signedUrl) == "string" and signedUrl ~= "" then
			local ok, putErr = RollryAPI.putSignedFile(signedUrl, fileBytes, contentType)
			if not ok then
				return nil, putErr
			end
			uploadedCount = uploadedCount + 1
		end
	end

	return RollryAPI.completeUpload(baseUrl, apiKey, collectionId, {
		photoId = presigned.photoId,
		setId = presigned.setId,
		filename = filename,
		width = width or 1600,
		height = height or 1067,
		thumbhash = "",
		originalSizeBytes = #fileBytes,
		totalSizeBytes = #fileBytes * math.max(1, uploadedCount),
		keys = presigned.keys,
	})
end

return RollryAPI
