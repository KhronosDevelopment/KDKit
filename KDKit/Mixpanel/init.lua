local Client = require(script:WaitForChild("Client"))

export type Client = Client.Client
export type Properties = Client.Properties
export type ProfileUpdate = Client.ProfileUpdate
export type JsonValueL = Client.JsonValueL

return {
    Client = Client,
}
