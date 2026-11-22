-- Self-damage from your own HE rounds and snowballs ignores these bonuses:
--   * Iron Man basic (Enforcer): player armor_multiplier, +30% armor
--   * Crew Chief card 7 (from anyone in the crew): team armor multiplier, +5% armor
--   * Bot armor ability: team crew_add_armor, +30 armor
--   * Crew Chief damage reduction from teammates: team 8% (card 1) and 8% per hostage (card 9)
-- The hit strips the bonus part of your armor for free, so the health you lose
-- is what you'd lose without those bonuses. All other damage is unchanged.

FixHE = FixHE or {}
FixHE.ignore_armor_bonuses = true -- set to false to turn this off

local function is_ignored_upgrade(category, upgrade)
	return (category == "player" and upgrade == "armor_multiplier") or (category == "team" and upgrade == "crew_add_armor")
end

local function is_ignored_team_upgrade(category, upgrade)
	return (category == "armor" and upgrade == "multiplier") or category == "damage_dampener"
end

-- Runs fn(...) with the upgrades above reading as "not owned".
local function without_bonuses(fn, ...)
	local pm = managers.player
	local own_uv, own_tuv = rawget(pm, "upgrade_value"), rawget(pm, "team_upgrade_value")
	local uv, tuv = pm.upgrade_value, pm.team_upgrade_value

	pm.upgrade_value = function(self, category, upgrade, default)
		if is_ignored_upgrade(category, upgrade) then
			return default or 0
		end
		return uv(self, category, upgrade, default)
	end
	pm.team_upgrade_value = function(self, category, upgrade, default)
		if is_ignored_team_upgrade(category, upgrade) then
			return default or 0
		end
		return tuv(self, category, upgrade, default)
	end

	local ok, result = pcall(fn, ...)

	pm.upgrade_value, pm.team_upgrade_value = own_uv, own_tuv

	if not ok then
		log("[fixHE] " .. tostring(result))
		return nil
	end

	return result
end

if RequiredScript == "lib/units/weapons/raycastweaponbase" and InstantExplosiveBulletBase and not FixHE._bullet_hooked then
	FixHE._bullet_hooked = true

	-- Flag the explosion as yours while it deals its damage (damage is dealt synchronously).
	local orig_on_collision_server = InstantExplosiveBulletBase.on_collision_server
	function InstantExplosiveBulletBase:on_collision_server(position, normal, damage, user_unit, weapon_unit, owner_peer_id, ...)
		local session = managers.network and managers.network:session()
		local local_peer = session and session:local_peer()
		-- Snowballs (InstantSnowballBase) are a subclass that reuses this function.
		local own_class = self == InstantExplosiveBulletBase or (InstantSnowballBase and self == InstantSnowballBase)
		local own = own_class and local_peer and local_peer:id() == owner_peer_id

		if not own then
			return orig_on_collision_server(self, position, normal, damage, user_unit, weapon_unit, owner_peer_id, ...)
		end

		FixHE._own_he = true
		orig_on_collision_server(self, position, normal, damage, user_unit, weapon_unit, owner_peer_id, ...)
		FixHE._own_he = nil
	end
end

if RequiredScript == "lib/units/beings/player/playerdamage" and not FixHE._damage_hooked then
	FixHE._damage_hooked = true

	local function own_he_hit(attack_data)
		return FixHE._own_he and FixHE.ignore_armor_bonuses and attack_data and attack_data.variant == "explosion"
	end

	-- Damage reduction from teammates' Crew Chief is skipped for your own HE hits.
	local orig_damage_explosion = PlayerDamage.damage_explosion
	function PlayerDamage:damage_explosion(attack_data, ...)
		if not own_he_hit(attack_data) or self._fixhe_in_explosion then
			return orig_damage_explosion(self, attack_data, ...)
		end

		local pm = managers.player
		local own_dr = rawget(pm, "damage_reduction_skill_multiplier")
		local dr = pm.damage_reduction_skill_multiplier

		pm.damage_reduction_skill_multiplier = function(pm_self, ...)
			return without_bonuses(dr, pm_self, ...) or dr(pm_self, ...)
		end
		self._fixhe_in_explosion = true

		local ok, err = pcall(orig_damage_explosion, self, attack_data, ...)

		self._fixhe_in_explosion = nil
		pm.damage_reduction_skill_multiplier = own_dr

		if not ok then
			error(err, 0)
		end
	end

	-- The armor above the no-bonus max is bonus armor: the hit eats it for free.
	local orig_calc_armor_damage = PlayerDamage._calc_armor_damage
	function PlayerDamage:_calc_armor_damage(attack_data)
		if own_he_hit(attack_data) and attack_data.damage then
			local armor = self:get_real_armor() or 0
			local base_max = armor > 0 and without_bonuses(self._max_armor, self)

			if base_max and armor > base_max then
				attack_data.damage = attack_data.damage + (armor - base_max)
			end
		end

		return orig_calc_armor_damage(self, attack_data)
	end
end
