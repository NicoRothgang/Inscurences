--!strict
--[[
	GameConfig  (ModuleScript)
	Pfad: ReplicatedStorage/Shared/Configs/GameConfig

	Technische Grundeinstellungen: Grid, Grundstücke, Kamera, Eingabe, Speichern, Netzwerk.
	Spielwerte (Preise, Startgeld, XP) liegen in Economy / Levels.
]]

local GameConfig = {}

GameConfig.Grid = {
	CellSize = 4, -- Studs pro Grid-Feld
}

GameConfig.Plot = {
	MaxPlots = 6, -- muss >= maximale Spielerzahl pro Server sein (Game Settings > Places > Max Players)
	Columns = 3, -- Grundstücke pro Reihe
	GroundCells = 30, -- Kantenlänge eines Grundstücks in Feldern (30 * 4 = 120 Studs)
	Spacing = 40, -- Abstand zwischen zwei Grundstücken in Studs
	GroundY = 0, -- Höhe der Gras-Oberfläche
	FloorHeight = 0.4, -- Dicke der Café-Bodenfliesen
	StartCafeSize = Vector2.new(10, 10), -- Startgröße des Cafés in Feldern (X, Z)
	MaxCafeSize = Vector2.new(20, 20), -- maximale Café-Größe nach allen Erweiterungen
	GraveyardWidth = 32, -- Wiese links neben dem Grundstück für den Zombie-Friedhof (gegenüber der Tür)
	CameraBoundsPadding = 12, -- Kamera-Fokus bleibt mind. so viele Studs innerhalb des Grundstücks
}

GameConfig.Build = {
	DoorCellZ = 3, -- Tür in der linken Wand, auf Höhe dieser Feld-Zeile (z)
	DoorReservedDepth = 2, -- so viele Felder hinter der Tür müssen frei bleiben (Eingang)
	MaxObjects = 150, -- maximale Anzahl platzierter Objekte pro Café (Performance)
	WallHeight = 10,
	WallThickness = 1,
	WindowEvery = 3, -- jedes n-te Wandfeld bekommt ein Fenster
	PathLength = 8, -- Weg von der Tür nach links (Studs), dann nach vorne zum Gehweg
}

GameConfig.Camera = {
	FieldOfView = 14, -- klein = fast orthografischer Look
	Pitch = 38, -- Neigung nach unten in Grad
	StartYaw = 45, -- horizontale Drehung in Grad (45 = klassische Iso-Ansicht)
	RotateStep = 90, -- Drehschritt der Dreh-Buttons
	MinDistance = 110, -- nah (reingezoomt)
	MaxDistance = 400, -- weit (rausgezoomt) – weiter verschwindet das Café aus der Sicht
	DefaultDistance = 310,
	PanSmoothing = 14, -- je höher, desto direkter folgt die Kamera
	DragSmoothing = 28, -- Glättung während Finger/Maus zieht
	ZoomSmoothing = 10,
	RotateSmoothing = 8,
	InertiaDamping = 5, -- Abbremsen nach dem Loslassen
	MaxInertiaSpeed = 250, -- Studs/s
	KeyboardPanSpeed = 70, -- Studs/s bei Standard-Zoom (WASD / Pfeiltasten)
	WheelZoomStep = 0.88, -- Faktor pro Mausrad-Raster
	ButtonZoomStep = 0.8, -- Faktor pro Zoom-Button-Druck
}

GameConfig.Input = {
	DragThreshold = 10, -- Pixel, ab denen aus einem Tap ein Drag wird
}

GameConfig.Data = {
	StoreName = "ZombieCafe_PlayerData_v1",
	KeyPrefix = "Player_",
	AutosaveInterval = 120, -- Sekunden
	LockTimeout = 360, -- Sekunden: älteres fremdes Session-Lock gilt als verwaist (muss > 2x AutosaveInterval sein)
	LockWaitAttempts = 5, -- so oft wird auf ein fremdes Lock gewartet, danach wird es übernommen
	LockWaitDelay = 6, -- Sekunden zwischen zwei Lock-Versuchen
	MaxRetries = 5, -- Wiederholungen bei DataStore-Fehlern
	RetryBaseDelay = 1, -- Sekunden, verdoppelt sich pro Versuch
	ShutdownTimeout = 25, -- maximale Wartezeit in BindToClose
	ClientWaitTimeout = 60, -- so lange wartet GetPlayerData auf geladene Daten
}

GameConfig.Net = {
	DefaultRate = 8, -- erlaubte Anfragen pro Sekunde und Remote
	DefaultBurst = 16, -- kurzzeitiger Puffer
}

return GameConfig
