--!strict
--[[
	Types  (ModuleScript)
	Pfad: ReplicatedStorage/Shared/Util/Types

	Gemeinsame Typdefinitionen für das Datenformat (Version 3).
]]

-- Ein platziertes Objekt auf dem Café-Grid
export type PlacedObject = {
	id: string, -- Id aus Configs/Furniture
	x: number,
	z: number,
	rot: number, -- 0..3
	paid: number, -- tatsächlich bezahlter Cash-Preis (Basis für die Verkaufs-Erstattung)
}

-- Herd-Zustand (Schlüssel = Objekt-Uid des Herds)
export type StoveData = {
	recipeId: string?,
	recipeLevel: number?, -- Rezept-Stufe beim Kochstart
	speedMul: number?, -- Café-Verbesserungen beim Kochstart
	freshMul: number?,
	portionMul: number?, -- Koch-Fähigkeit des Zombies
	startedAt: number?,
	pausedAt: number?,
	pausedTotal: number,
	upgrade: number,
}

-- Gerichte auf einer Theke (Schlüssel = Objekt-Uid der Theke, Plätze "1", "2", ...)
export type CounterSlot = {
	recipeId: string,
	portions: number,
}

export type CounterData = {
	slots: { [string]: CounterSlot },
}

export type QuestEntry = {
	id: string, -- Vorlage aus Configs/Quests
	goal: number,
	progress: number,
	claimed: boolean,
}

export type ZombieData = {
	name: string,
	profession: string, -- Id aus ZombieStats.Professions
	special: string?, -- Schlüssel aus ZombieStats.Specials
	energy: number,
	maxEnergy: number,
	tip: number,
	speed: number,
	attack: number,
	role: string, -- "Cook" | "Waiter" | "Rest"
	hat: string, -- Hut-Id oder "Profession" (= Berufshut)
	skin: number, -- Index in ZombieStats.SkinColors (vor der Infektion)
	createdAt: number,
	level: number?, -- Zombie-Level (fehlt = 1)
	xp: number?, -- Erfahrung im aktuellen Level
	grave: number?, -- Platz auf dem Friedhof neben dem Café (wird automatisch vergeben)
}

export type PlayerData = {
	version: number,

	-- Währungen & Fortschritt
	cash: number,
	toxin: number,
	xp: number, -- Fortschritt innerhalb des aktuellen Levels
	level: number,
	cafeRating: number, -- 0..5 Sterne

	-- Café
	plot: {
		sizeX: number,
		sizeZ: number,
		objects: { [string]: PlacedObject },
		nextUid: number,
		floorStyle: string,
		wallStyle: string,
		ownedStyles: { [string]: boolean },
		gifts: { [string]: number }?,
	},

	stoves: { [string]: StoveData },
	counters: { [string]: CounterData },
	fridge: { [string]: number }, -- Rezept-Id -> Anzahl gelagerter Gerichte
	unlockedRecipes: { [string]: boolean },
	recipeLevels: { [string]: number },
	upgrades: { [string]: number },

	zombies: { [string]: ZombieData },
	nextZombieId: number,
	ownedHats: { [string]: boolean },

	generators: { [string]: { lastCollect: number } },
	graves: { [string]: { lastUsed: number, used: boolean } },
	raids: { [string]: { cooldownUntil: number, wins: number } },

	daily: { lastClaimDay: number, streak: number },
	tutorial: { completed: boolean, step: number, freeInfectUsed: boolean? },

	quests: { day: number, week: number, daily: { QuestEntry }, weekly: { QuestEntry } },
	achievements: { [string]: number },
	collection: { recipes: { [string]: boolean }, professions: { [string]: boolean } },
	social: { likesReceived: number, likeDay: number, likedToday: { [string]: boolean }, giftDay: number, giftsSent: number, helpDay: number, helpsToday: number },
	rebirths: number,
	crew: { id: string, week: number, claimed: number },
	purchases: { receipts: { [string]: number }, vipZombieGranted: boolean },

	ingredients: { [string]: number },
	pets: { list: { [string]: { id: string, golden: boolean? } }, equipped: { string }, nextUid: number },
	petIndex: { [string]: boolean },
	sim: { unlocked: { [string]: boolean }, lastArea: string },

	stats: {
		firstJoin: number,
		lastOnline: number,
		totalPlaySeconds: number,
		sessions: number,
		customersServed: number,
		customersAngry: number,
		dishesCooked: number,
		raidsWon: number,
		infected: number,
		cashEarned: number,
		vipServed: number,
		wishesFulfilled: number,
		satisfaction: number, -- gleitender Durchschnitt 0..5
		starPenalties: { any }?, -- Ablaufzeiten (os.time) von Stern-Abzügen durch unbediente Gäste
	},

	event: any?, -- Event-Raum (Configs/EventPass)
	eventGuests: { [string]: boolean }?,
	settings: { music: boolean, sfx: boolean, cafeClosed: boolean? },
}

return {}
