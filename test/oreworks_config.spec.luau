-- selene: allow(undefined_variable)

return function()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")

	local configFolder = ReplicatedStorage:WaitForChild("TycoonShared"):WaitForChild("Config")
	local OreworksConfig = require(configFolder:WaitForChild("OreworksConfig"))

	describe("Voltage Oreworks config", function()
		it("clamps ore roll tiers to the eight configured tiers", function()
			expect(OreworksConfig.GetEffectiveTier(0)).to.equal(1)
			expect(OreworksConfig.GetEffectiveTier(1)).to.equal(1)
			expect(OreworksConfig.GetEffectiveTier(99)).to.equal(8)
		end)

		it("uses the requested tier outcome odds", function()
			expect(OreworksConfig.RollOutcome(1, 25)).to.equal("Nothing")
			expect(OreworksConfig.RollOutcome(1, 75)).to.equal("CashOre")
			expect(OreworksConfig.RollOutcome(8, 3)).to.equal("Nothing")
			expect(OreworksConfig.RollOutcome(8, 30)).to.equal("CashOre")
			expect(OreworksConfig.RollOutcome(8, 80)).to.equal("CurrencyOre")
			expect(OreworksConfig.RollOutcome(8, 98)).to.equal("SuperOre")
		end)

		it("caps Arc Amplifier ore multipliers", function()
			expect(OreworksConfig.GetArcMultiplier(0)).to.equal(1)
			expect(OreworksConfig.GetArcMultiplier(1000)).to.equal(
				OreworksConfig.ArcAmplifier.MaximumMultiplier
			)
		end)
	end)
end
