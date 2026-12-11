local Players = game:GetService("Players")
local localPlayer = Players.LocalPlayer
while not localPlayer do
	Players:GetPropertyChangedSignal("LocalPlayer"):Wait()
	localPlayer = Players.LocalPlayer
end

localPlayer:Kick("you got banned for exploiting gng")
