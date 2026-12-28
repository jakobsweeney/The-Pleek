--!strict
-- Types

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Packages = ReplicatedStorage.Packages
local Promise = require(Packages.Promise)
local Signal = require(Packages.Signal)

local Content = ReplicatedStorage.Content

local rig = Content.Prefabs.Other.Rig
export type Promise = typeof(Promise.new(...))
export type Signal = typeof(Signal.new())
export type RobloxCharacter = typeof(rig)
export type RobloxHumanoid = typeof(rig.Humanoid)

return newproxy(false)
