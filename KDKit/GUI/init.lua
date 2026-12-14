local App = require("@self/App")
local Button = require("@self/Button")
local Animate = require("@self/Animate")

export type App = App.App
export type Button = Button.Button

return {
    App = App,
    Button = Button,
    Animate = Animate,
    start = Button.start,
}
