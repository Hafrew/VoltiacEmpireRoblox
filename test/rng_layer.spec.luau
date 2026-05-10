-- selene: allow(undefined_variable)

return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local ServerScriptService = game:GetService("ServerScriptService")

	local configFolder = ReplicatedStorage:WaitForChild("TycoonShared"):WaitForChild("Config")
	local tycoonServer = ServerScriptService:WaitForChild("TycoonServer")

	local ButtonCatalog = require(configFolder:WaitForChild("ButtonCatalog"))
	local RngConfig = require(configFolder:WaitForChild("RngConfig"))
	local PlayerDataService = require(tycoonServer:WaitForChild("PlayerDataService"))
	local RngService = require(tycoonServer:WaitForChild("RngService"))
	local EconomyService = require(tycoonServer:WaitForChild("EconomyService"))

	describe("RNG layer data", function()
		it("normalizes new RNG fields", function()
			local data = PlayerDataService.NormalizeData({
				Cash = 0,
			})

			expect(data.RngPoints).to.equal(0)
			expect(data.RngLayerUnlocked).to.equal(false)
			expect(type(data.ProducerTiers)).to.equal("table")
		end)

		it("spends 3 RP once to unlock", function()
			local data = PlayerDataService.NormalizeData({
				Cash = 0,
				RebirthPoints = 3,
			})

			local success = RngService.ApplyUnlockToData(data)
			expect(success).to.equal(true)
			expect(data.RebirthPoints).to.equal(0)
			expect(data.RngLayerUnlocked).to.equal(true)

			local secondSuccess, reason = RngService.ApplyUnlockToData(data)
			expect(secondSuccess).to.equal(false)
			expect(reason).to.equal("AlreadyUnlocked")
			expect(data.RebirthPoints).to.equal(0)
		end)
	end)

	describe("RNG producer tiers", function()
		it("uses weighted halving odds and gentle multipliers", function()
			expect(RngConfig.GetTierWeight(1)).to.equal(60)
			expect(RngConfig.GetTierWeight(2)).to.equal(30)
			expect(RngConfig.GetTierWeight(3)).to.equal(15)
			expect(RngConfig.GetTierMultiplier(0)).to.equal(1)
			expect(math.abs(RngConfig.GetTierMultiplier(3) - 1.3) < 0.001).to.equal(true)
		end)

		it("never downgrades an existing producer tier", function()
			local data = PlayerDataService.NormalizeData({
				Cash = 0,
				ProducerTiers = {
					BasicDropper = 4,
				},
			})

			local improved, previousTier, currentTier =
				RngService.ApplyTierRoll(data, "BasicDropper", 2)
			expect(improved).to.equal(false)
			expect(previousTier).to.equal(4)
			expect(currentTier).to.equal(4)
			expect(data.ProducerTiers.BasicDropper).to.equal(4)
		end)

		it("applies producer tier multipliers to base income gains", function()
			EconomyService.Init({
				PaybackMinutes = {
					Minimum = 1,
					Maximum = 5,
				},
			}, PlayerDataService, {}, ButtonCatalog, RngConfig)

			local data = PlayerDataService.NormalizeData({
				Cash = 0,
				ProducerTiers = {
					BasicDropper = 2,
				},
			})
			local buttonDef = ButtonCatalog.GetButton("BasicDropper")
			local baseGain = EconomyService.CalculateBaseIncomeGain(buttonDef, 120, data)
			local untieredGain = EconomyService.CalculateBaseIncomeGain(buttonDef, 120, {
				Cash = 0,
			})

			expect(math.abs(baseGain - untieredGain * 1.2) < 0.001).to.equal(true)
		end)
	end)
end
