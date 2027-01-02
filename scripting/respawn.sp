// 1 vs All Respawn: in modes where everyone fights one boss, dead players come back after a while. The wait grows with
// the number of players at the start of the round. It works in rounds of TF2's Arena mode, which Deathrun, VS Saxton Hale
// and Freak Fortress use.
#pragma semicolon 1
#pragma newdecls required

#include <sourcemod>
#include <sdktools>
#include <tf2_stocks>
#tryinclude <titan_build> // written by the release build

#if defined TITAN_BUILD_VERSION
	#define PLUGIN_VERSION TITAN_BUILD_VERSION
#else
	#define PLUGIN_VERSION "2.1"
#endif

#define GAMETYPE_ARENA 4
#define LIST_MAX 5			// Names in the list: a HUD text has room for about 200 letters

enum struct Wait
{
	float back;				// Game time at which the player comes back, 0.0: does not wait
	int total;				// Seconds of the whole wait
	int used;				// Times the player came back in this round
}

// What can stand between { and } in the chat tag. The numbers are those of morecolors.inc, which the plugin used before.
static const char g_sColorNames[][] = { "white", "grey", "gray", "silver", "black", "red", "blue", "green", "lime", "yellow", "gold",
	"orange", "pink", "purple", "violet", "thistle", "cyan", "normal", "unique", "vintage", "genuine", "strange", "unusual", "haunted",
	"collectors" };
static const char g_sColorCodes[][] = { "FFFFFF", "CCCCCC", "CCCCCC", "C0C0C0", "000000", "FF4040", "99CCFF", "3EFF3E", "00FF00", "FFFF00", "FFD700",
	"FFA500", "FFC0CB", "800080", "EE82EE", "D8BFD8", "00FFFF", "B2B2B2", "FFD700", "476291", "4D7455", "CF6A32", "8650AC", "38F3AB",
	"AA0000" };

ConVar g_cvEnabled;
ConVar g_cvTag;
ConVar g_cvTeam;
ConVar g_cvMinPlayers;
ConVar g_cvBots;
ConVar g_cvTime;
ConVar g_cvTimePerPlayer;
ConVar g_cvRespawns;
ConVar g_cvIntro;
ConVar g_cvPrepare;
ConVar g_cvList;
ConVar g_cvListSize;
ConVar g_cvListX;
ConVar g_cvListY;
ConVar g_cvTextX;
ConVar g_cvTextY;
ConVar g_cvColor;
ConVar g_cvAnnounce;

Handle g_hTextHud;
Handle g_hListHud;
Handle g_hTimer;			// Runs once a second, only during a round

bool g_bMap;				// A map is running
bool g_bRound;				// A round is running in which players come back
int g_iPlayers;				// Players at the start of that round
int g_iColor[3];
char g_sTag[320];
Wait g_Wait[MAXPLAYERS + 1];

public Plugin myinfo =
{
	name = "Titan 2 - 1 vs All Respawn",
	author = "myst",
	description = "Adds a respawn feature to boss gamemodes like Deathrun, VSH and Freak Fortress, aka a second life.",
	version = PLUGIN_VERSION,
	url = "https://titan.tf"
};

public void OnPluginStart()
{
	LoadTranslations("1vsall-respawn.phrases");

	g_cvEnabled = CreateConVar("sm_1vA_enabled", "1", "1: dead players come back. 0: the plugin does nothing.", _, true, 0.0, true, 1.0);
	g_cvTag = CreateConVar("sm_1vA_tag", "{grey}[VSH]{white}", "Text in front of every chat line. Colors: names like {grey} or codes like {#CCCCCC}.");
	g_cvTeam = CreateConVar("sm_1vA_team", "2", "The team that comes back. 2: RED, 3: BLU.", _, true, 2.0, true, 3.0);
	g_cvMinPlayers = CreateConVar("sm_1vA_minplayers", "2", "Players that team needs at the start of a round. With fewer, nobody comes back in that round.", _, true, 1.0);
	g_cvBots = CreateConVar("sm_1vA_bots", "0", "1: bots come back too. 0: only real players.", _, true, 0.0, true, 1.0);
	g_cvTime = CreateConVar("sm_1vA_respawntime", "20", "Seconds every dead player waits.", _, true, 0.0);
	g_cvTimePerPlayer = CreateConVar("sm_1vA_respawnperplayertime", "15", "Extra seconds for each player the team had at the start of the round.");
	g_cvRespawns = CreateConVar("sm_1vA_respawns", "0", "How often a player can come back in one round. 0: no limit.", _, true, 0.0);
	g_cvIntro = CreateConVar("sm_1vA_introtime", "10", "For this many seconds a dead player sees the whole wait, before the countdown shows.", _, true, 0.0);
	g_cvPrepare = CreateConVar("sm_1vA_preparetime", "10", "For the last seconds of the wait the text says to prepare.", _, true, 0.0);
	g_cvList = CreateConVar("sm_1vA_leaderboards", "1", "1: everyone sees a list of who comes back next. 0: no list.", _, true, 0.0, true, 1.0);
	g_cvListSize = CreateConVar("sm_1vA_leaderboards_size", "3", "Names in that list.", _, true, 1.0, true, float(LIST_MAX));
	g_cvListX = CreateConVar("sm_1vA_leaderboards_hud_x", "0.01", "Where the list is, from 0.0 (left) to 1.0 (right). -1.0: in the middle.", _, true, -1.0, true, 1.0);
	g_cvListY = CreateConVar("sm_1vA_leaderboards_hud_y", "0.01", "Where the list is, from 0.0 (top) to 1.0 (bottom). -1.0: in the middle.", _, true, -1.0, true, 1.0);
	g_cvTextX = CreateConVar("sm_1vA_respawn_hud_x", "-1.0", "Where the text for a dead player is, from 0.0 (left) to 1.0 (right). -1.0: in the middle.", _, true, -1.0, true, 1.0);
	g_cvTextY = CreateConVar("sm_1vA_respawn_hud_y", "-1.0", "Where the text for a dead player is, from 0.0 (top) to 1.0 (bottom). -1.0: in the middle.", _, true, -1.0, true, 1.0);
	g_cvColor = CreateConVar("sm_1vA_hud_color", "255 255 255", "Color of both: red, green and blue, from 0 to 255.");
	g_cvAnnounce = CreateConVar("sm_1vA_announce", "1", "1: the chat says how long the wait is and who came back. 0: it does not.", _, true, 0.0, true, 1.0);
	AutoExecConfig(true, "1vsall-respawn");

	g_cvEnabled.AddChangeHook(OnEnabledChanged);
	g_cvTag.AddChangeHook(OnLookChanged);
	g_cvColor.AddChangeHook(OnLookChanged);
	ReadTag();
	ReadColor();

	HookEvent("teamplay_round_start", Event_RoundOver, EventHookMode_PostNoCopy); // also a restart without a winner
	HookEvent("teamplay_round_win", Event_RoundOver, EventHookMode_PostNoCopy);
	HookEvent("arena_round_start", Event_RoundStart, EventHookMode_PostNoCopy);
	HookEvent("player_spawn", Event_Spawn);
	HookEvent("player_death", Event_Death, EventHookMode_Pre);

	g_hTextHud = CreateHudSynchronizer();
	g_hListHud = CreateHudSynchronizer();
}

public void OnPluginEnd()
{
	ClearHud();
}

public void OnMapStart()
{
	g_bMap = true;
}

/** Also when the plugin is loaded in the middle of a map. */
public void OnConfigsExecuted()
{
	JoinRound();
}

public void OnMapEnd()
{
	g_bMap = false;
	StopRound();
	delete g_hTimer;
}

/** After the death that leaving can cause, so the next one in this slot starts with nothing. */
public void OnClientDisconnect_Post(int client)
{
	Reset(client);
}

public void OnEnabledChanged(ConVar convar, const char[] oldValue, const char[] newValue)
{
	if (g_cvEnabled.BoolValue)
	{
		JoinRound();
	}
	else
	{
		ClearHud();
		StopRound();
	}
}

/* ------------------------------- the round ------------------------------- */

public void Event_RoundOver(Event event, const char[] name, bool dontBroadcast)
{
	ClearHud();
	StopRound();
}

/** The gates are open and the fight begins. */
public void Event_RoundStart(Event event, const char[] name, bool dontBroadcast)
{
	StopRound();
	int players = CountPlayers(true);
	if (!g_cvEnabled.BoolValue || players < g_cvMinPlayers.IntValue)
	{
		return;
	}
	StartRound(players);
	if (!g_cvAnnounce.BoolValue)
	{
		return;
	}
	char time[64];
	for (int client = 1; client <= MaxClients; client++)
	{
		if (IsPlayer(client))
		{
			TimeText(client, WaitTime(), time, sizeof(time));
			PrintToChat(client, "\x01%s %T", g_sTag, "Round Start", client, time);
		}
	}
}

/** The plugin was loaded or turned on during a round: who is dead already waits from now on. */
void JoinRound()
{
	if (g_bRound || !g_bMap || !g_cvEnabled.BoolValue || !ArenaRuns())
	{
		return;
	}
	int players = CountPlayers(false);
	if (players < g_cvMinPlayers.IntValue)
	{
		return;
	}
	StartRound(players);
	for (int client = 1; client <= MaxClients; client++)
	{
		if (ComesBack(client) && TF2_GetPlayerClass(client) != TFClass_Unknown && CanRespawn(client))
		{
			StartWait(client);
		}
	}
}

void StartRound(int players)
{
	g_bRound = true;
	g_iPlayers = players;
	if (g_hTimer == null)
	{
		g_hTimer = CreateTimer(1.0, Timer_Second, _, TIMER_REPEAT);
	}
}

/** The timer sees it and stops by itself. */
void StopRound()
{
	g_bRound = false;
	for (int client = 1; client <= MaxClients; client++)
	{
		Reset(client);
	}
}

void Reset(int client)
{
	g_Wait[client].back = 0.0;
	g_Wait[client].total = 0;
	g_Wait[client].used = 0;
}

/** A round of the Arena mode is in RoundState_Stalemate from its start to its end. */
bool ArenaRuns()
{
	return (GameRules_GetProp("m_nGameType") == GAMETYPE_ARENA || FindEntityByClassname(-1, "tf_logic_arena") != -1)
		&& GameRules_GetRoundState() == RoundState_Stalemate && GameRules_GetProp("m_bInWaitingForPlayers", 1) == 0;
}

/** Players on the team that comes back, bots too. */
int CountPlayers(bool alive)
{
	int count = 0;
	for (int client = 1; client <= MaxClients; client++)
	{
		if (IsPlayer(client) && GetClientTeam(client) == g_cvTeam.IntValue && (!alive || IsPlayerAlive(client)))
		{
			count++;
		}
	}
	return count;
}

/* -------------------------------- the wait ------------------------------- */

public Action Event_Death(Event event, const char[] name, bool dontBroadcast)
{
	// A Dead Ringer only looks like a death: the Spy is still alive
	if (!g_bRound || event.GetInt("death_flags") & TF_DEATHFLAG_DEADRINGER)
	{
		return Plugin_Continue;
	}
	// The team counts when the wait is over: who leaves it for a moment can still be back in time
	int client = GetClientOfUserId(event.GetInt("userid"));
	if (ComesBack(client))
	{
		StartWait(client);
	}
	return Plugin_Continue;
}

/** However the player came back, the wait is over. */
public void Event_Spawn(Event event, const char[] name, bool dontBroadcast)
{
	g_Wait[GetClientOfUserId(event.GetInt("userid"))].back = 0.0;
}

void StartWait(int client)
{
	g_Wait[client].back = 0.0;
	if (g_cvRespawns.IntValue > 0 && g_Wait[client].used >= g_cvRespawns.IntValue)
	{
		if (GetClientTeam(client) == g_cvTeam.IntValue)
		{
			PrintToChat(client, "\x01%s %T", g_sTag, "No Respawns Left", client);
		}
		return;
	}
	g_Wait[client].total = WaitTime();
	g_Wait[client].back = GetGameTime() + float(g_Wait[client].total);
}

int WaitTime()
{
	int time = g_cvTime.IntValue + g_iPlayers * g_cvTimePerPlayer.IntValue;
	return time > 1 ? time : 1;
}

public Action Timer_Second(Handle timer)
{
	if (!g_bRound)
	{
		g_hTimer = null;
		return Plugin_Stop;
	}
	int waiting[MAXPLAYERS + 1], count;
	for (int client = 1; client <= MaxClients; client++)
	{
		if (g_Wait[client].back == 0.0 || !IsPlayer(client))
		{
			continue;
		}
		int left = RoundToNearest(g_Wait[client].back - GetGameTime());
		if (left <= 0)
		{
			g_Wait[client].back = 0.0;
			if (CanRespawn(client))
			{
				BringBack(client);
			}
		}
		else if (CanRespawn(client))
		{
			ShowWait(client, left);
			waiting[count++] = client;
		}
	}
	if (count > 0 && g_cvList.BoolValue)
	{
		ShowList(waiting, count);
	}
	return Plugin_Continue;
}

void BringBack(int client)
{
	TF2_RespawnPlayer(client);
	if (!IsPlayerAlive(client)) // no class yet, or another plugin does not want it
	{
		return;
	}
	g_Wait[client].used++;
	SetText(g_cvTextX, g_cvTextY, 3.0);
	ShowSyncHudText(client, g_hTextHud, "%T", "You Have Respawned", client);
	if (!g_cvAnnounce.BoolValue)
	{
		return;
	}
	for (int i = 1; i <= MaxClients; i++)
	{
		if (IsPlayer(i))
		{
			PrintToChat(i, "\x01%s %T", g_sTag, "Has Respawned", i, client);
		}
	}
}

/** Dead and on the team that comes back: not with the spectators or the boss. */
bool CanRespawn(int client)
{
	return GetClientTeam(client) == g_cvTeam.IntValue && !IsPlayerAlive(client);
}

bool ComesBack(int client)
{
	return IsPlayer(client) && (g_cvBots.BoolValue || !IsFakeClient(client));
}

bool IsPlayer(int client)
{
	return client > 0 && IsClientInGame(client) && !IsClientSourceTV(client) && !IsClientReplay(client);
}

/* --------------------------------- the HUD -------------------------------- */

void ShowWait(int client, int left)
{
	SetText(g_cvTextX, g_cvTextY, 1.1);
	if (left > g_Wait[client].total - g_cvIntro.IntValue)
	{
		char time[64];
		TimeText(client, g_Wait[client].total, time, sizeof(time));
		ShowSyncHudText(client, g_hTextHud, "%T", "You Will Respawn", client, time);
	}
	else if (left <= g_cvPrepare.IntValue)
	{
		ShowSyncHudText(client, g_hTextHud, "%T", "Prepare To Respawn", client, left / 60, left % 60);
	}
	else
	{
		ShowSyncHudText(client, g_hTextHud, "%T", "Respawning", client, left / 60, left % 60);
	}
}

void ShowList(int[] waiting, int count)
{
	char text[256], name[MAX_NAME_LENGTH];
	int length;
	SortCustom1D(waiting, count, Sort_Soonest);
	for (int i = 0; i < count && i < g_cvListSize.IntValue; i++)
	{
		int left = RoundToNearest(g_Wait[waiting[i]].back - GetGameTime());
		GetClientName(waiting[i], name, sizeof(name));
		length += FormatEx(text[length], sizeof(text) - length, "%s%s - %02d:%02d", i == 0 ? "" : "\n", name, left / 60, left % 60);
	}
	SetText(g_cvListX, g_cvListY, 1.1);
	for (int client = 1; client <= MaxClients; client++)
	{
		if (IsPlayer(client))
		{
			ShowSyncHudText(client, g_hListHud, "%s", text);
		}
	}
}

public int Sort_Soonest(int a, int b, const int[] array, Handle data)
{
	if (g_Wait[a].back == g_Wait[b].back)
	{
		return a - b;
	}
	return g_Wait[a].back < g_Wait[b].back ? -1 : 1;
}

void SetText(ConVar x, ConVar y, float hold)
{
	SetHudTextParams(x.FloatValue, y.FloatValue, hold, g_iColor[0], g_iColor[1], g_iColor[2], 255);
}

void ClearHud()
{
	if (!g_bRound)
	{
		return;
	}
	for (int client = 1; client <= MaxClients; client++)
	{
		if (IsPlayer(client))
		{
			ClearSyncHud(client, g_hTextHud);
			ClearSyncHud(client, g_hListHud);
		}
	}
}

void TimeText(int client, int seconds, char[] text, int size)
{
	if (seconds >= 60)
	{
		FormatEx(text, size, "%T", "Minutes And Seconds", client, seconds / 60, seconds % 60);
	}
	else
	{
		FormatEx(text, size, "%T", "Seconds", client, seconds);
	}
}

/* --------------------------- the tag and the color ------------------------ */

public void OnLookChanged(ConVar convar, const char[] oldValue, const char[] newValue)
{
	ReadTag();
	ReadColor();
}

/** Puts the color codes of the chat in place of {grey} and {#CCCCCC}. Other words in braces stay as they are. */
void ReadTag()
{
	char raw[128], word[16], code[8];
	int length;
	g_cvTag.GetString(raw, sizeof(raw));
	for (int i = 0; raw[i] != '\0'; i++)
	{
		int end = raw[i] == '{' ? FindCharInString(raw[i], '}') : -1;
		if (end > 1 && end <= sizeof(word))
		{
			strcopy(word, end, raw[i + 1]);
			if (ColorCode(word, code, sizeof(code)))
			{
				length += strcopy(g_sTag[length], sizeof(g_sTag) - length, code);
				i += end;
				continue;
			}
		}
		g_sTag[length++] = raw[i];
	}
	g_sTag[length] = '\0';
}

bool ColorCode(const char[] word, char[] code, int size)
{
	if (StrEqual(word, "default", false))
	{
		strcopy(code, size, "\x01");
		return true;
	}
	if (word[0] == '#' && strlen(word) == 7)
	{
		for (int i = 1; i < 7; i++)
		{
			int letter = CharToLower(word[i]);
			if (!IsCharNumeric(letter) && (letter < 'a' || letter > 'f'))
			{
				return false;
			}
		}
		strcopy(code, size, word);
		code[0] = '\x07';
		return true;
	}
	for (int i = 0; i < sizeof(g_sColorNames); i++)
	{
		if (StrEqual(word, g_sColorNames[i], false))
		{
			FormatEx(code, size, "\x07%s", g_sColorCodes[i]);
			return true;
		}
	}
	return false;
}

/** White when it is not three numbers. */
void ReadColor()
{
	char text[32], parts[3][8];
	g_cvColor.GetString(text, sizeof(text));
	TrimString(text);
	bool good = ExplodeString(text, " ", parts, sizeof(parts), sizeof(parts[])) == 3;
	for (int i = 0; i < 3; i++)
	{
		int value = good ? StringToInt(parts[i]) : 255;
		g_iColor[i] = value < 0 ? 0 : value > 255 ? 255 : value;
	}
}
