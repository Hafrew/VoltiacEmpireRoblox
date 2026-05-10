local RngConfig = {}

RngConfig.UnlockRebirthPointCost = 3
RngConfig.RollRewardRngPoints = 1
RngConfig.RollCooldownSeconds = 0.2
RngConfig.RollMaxPerSecond = 5
RngConfig.MaxTier = 8
RngConfig.TierBaseWeight = 60
RngConfig.TierWeightMultiplier = 0.5
RngConfig.TierMultiplierStep = 0.10
RngConfig.MachinePosition = Vector3.new(12, 3, 20)

function RngConfig.GetTierWeight(tier)
	tier = math.floor(tonumber(tier) or 0)
	if tier < 1 then
		return 0
	end
	return RngConfig.TierBaseWeight * (RngConfig.TierWeightMultiplier ^ (tier - 1))
end

function RngConfig.GetTierMultiplier(tier)
	tier = math.max(math.floor(tonumber(tier) or 0), 0)
	return 1 + tier * RngConfig.TierMultiplierStep
end

function RngConfig.GetTierWeights()
	local weights = {}
	for tier = 1, RngConfig.MaxTier do
		weights[tier] = RngConfig.GetTierWeight(tier)
	end
	return weights
end

function RngConfig.RollTier(randomSource)
	local totalWeight = 0
	for tier = 1, RngConfig.MaxTier do
		totalWeight += RngConfig.GetTierWeight(tier)
	end

	local roll
	if type(randomSource) == "number" then
		roll = math.clamp(randomSource, 0, totalWeight)
	elseif typeof(randomSource) == "Random" then
		roll = randomSource:NextNumber(0, totalWeight)
	else
		roll = Random.new():NextNumber(0, totalWeight)
	end

	local running = 0
	for tier = 1, RngConfig.MaxTier do
		running += RngConfig.GetTierWeight(tier)
		if roll <= running then
			return tier
		end
	end

	return RngConfig.MaxTier
end

function RngConfig.GetBestTier(currentTier, rolledTier)
	currentTier = math.max(math.floor(tonumber(currentTier) or 0), 0)
	rolledTier = math.max(math.floor(tonumber(rolledTier) or 0), 0)
	return math.max(currentTier, rolledTier)
end

function RngConfig.CanUnlock(rebirthPoints, isUnlocked)
	if isUnlocked then
		return false
	end
	return (rebirthPoints or 0) >= RngConfig.UnlockRebirthPointCost
end

return RngConfig
