--!strict
--[[
	RateLimiter  (ModuleScript)
	Pfad: ReplicatedStorage/Shared/Util/RateLimiter

	Token-Bucket pro Schlüssel (z. B. UserId). Schützt Remotes vor Spam.
	rate  = nachgefüllte Tokens pro Sekunde
	burst = maximale Tokens (kurzzeitige Spitzen)
]]

local RateLimiter = {}
RateLimiter.__index = RateLimiter

type Bucket = { tokens: number, last: number }

export type RateLimiter = typeof(setmetatable(
	{} :: {
		rate: number,
		burst: number,
		buckets: { [any]: Bucket },
	},
	RateLimiter
))

function RateLimiter.new(rate: number, burst: number?): RateLimiter
	return setmetatable({
		rate = rate,
		burst = burst or rate,
		buckets = {},
	}, RateLimiter)
end

-- true = Anfrage erlaubt (verbraucht ein Token), false = zu viele Anfragen
function RateLimiter.Check(self: RateLimiter, key: any): boolean
	local now = os.clock()
	local bucket = self.buckets[key]
	if not bucket then
		bucket = { tokens = self.burst, last = now }
		self.buckets[key] = bucket
	end

	bucket.tokens = math.min(self.burst, bucket.tokens + (now - bucket.last) * self.rate)
	bucket.last = now

	if bucket.tokens >= 1 then
		bucket.tokens -= 1
		return true
	end
	return false
end

function RateLimiter.Remove(self: RateLimiter, key: any)
	self.buckets[key] = nil
end

return RateLimiter
