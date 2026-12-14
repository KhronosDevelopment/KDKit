local T = require("@self/types")
local Url = require("@self/Url")
local Request = require("@self/Request")
local Response = require("@self/Response")

export type Url = T.Url
export type Request = T.Request
export type Options = T.Options
export type Response = T.Response

local Requests = {
    Url = Url,
    Request = Request,
    Response = Response,
}

local function makeRequester(method: T.HttpMethod): (url: string | Url, options: Options?) -> Response
    return function(url, options)
        return Request.new(url, method, options):perform()
    end
end

Requests.get = makeRequester("GET")
Requests.post = makeRequester("POST")
Requests.patch = makeRequester("PATCH")
Requests.put = makeRequester("PUT")
Requests.delete = makeRequester("DELETE")
Requests.head = makeRequester("HEAD")
Requests.options = makeRequester("OPTIONS")

return Requests
