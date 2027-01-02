// For tools/live-test.sh: kills and moves bots on command, and writes to the log who dies, who spawns, when a round
// starts and ends, and every text the server sends to the bots. It looks at the game only, never at the respawn plugin.
// Only the test loads this plugin. It is not part of a release.
#pragma semicolon 1
#pragma newdecls required

#include <sourcemod>
#include <sdktools>
#include <tf2_stocks>

public Plugin myinfo = { name = "Respawn test", author = "titan.tf", description = "Kills bots and reads their texts", version = "1.0", url = "" };

int g_iRound;

// A "Name" is the start of a bot's name. Every time is the game time in tenths of a second.
public void OnPluginStart()
{
	RegServerCmd("rt_state", Command_State);	// says what the round and the two teams do
	RegServerCmd("rt_name", Command_Name);		// "Name": says the whole name
	RegServerCmd("rt_mark", Command_Mark);		// word: writes it to the log with the time
	RegServerCmd("rt_kill", Command_Kill);		// "Name"
	RegServerCmd("rt_team", Command_Team);		// "Name", number of the team
	HookEvent("arena_round_start", Event_Start, EventHookMode_Pre);		// before the plugin speaks
	HookEvent("teamplay_round_win", Event_Win);
	HookEvent("player_death", Event_Death);
	HookEvent("player_spawn", Event_Spawn);
	HookUserMessage(GetUserMessageId("HudMsg"), Message_Hud);
	HookUserMessage(GetUserMessageId("TextMsg"), Message_Chat);
	HookUserMessage(GetUserMessageId("SayText"), Message_Chat);
	HookUserMessage(GetUserMessageId("SayText2"), Message_Chat2);
}

/* ------------------------------- commands -------------------------------- */

public Action Command_State(int args)
{
	int all[4], alive[4];
	for (int client = 1; client <= MaxClients; client++)
	{
		if (IsClientInGame(client))
		{
			int team = GetClientTeam(client);
			all[team]++;
			alive[team] += IsPlayerAlive(client) ? 1 : 0;
		}
	}
	bool fight = GameRules_GetRoundState() == RoundState_Stalemate && GameRules_GetProp("m_bInWaitingForPlayers", 1) == 0;
	LogMessage("STATE fight %s, red %d of %d, blue %d of %d", fight ? "yes" : "no", alive[2], all[2], alive[3], all[3]);
	return Plugin_Handled;
}

public Action Command_Name(int args)
{
	char wanted[MAX_NAME_LENGTH];
	GetCmdArg(1, wanted, sizeof(wanted));
	int client = Find(wanted);
	if (client != 0)
	{
		LogMessage("NAME %s=%N", wanted, client);
	}
	return Plugin_Handled;
}

public Action Command_Mark(int args)
{
	char word[32];
	GetCmdArg(1, word, sizeof(word));
	LogMessage("MARK %d %s", Now(), word);
	return Plugin_Handled;
}

public Action Command_Kill(int args)
{
	char wanted[MAX_NAME_LENGTH];
	GetCmdArg(1, wanted, sizeof(wanted));
	int client = Find(wanted);
	if (client != 0 && IsPlayerAlive(client))
	{
		ForcePlayerSuicide(client);
	}
	return Plugin_Handled;
}

public Action Command_Team(int args)
{
	char wanted[MAX_NAME_LENGTH], team[4];
	GetCmdArg(1, wanted, sizeof(wanted));
	GetCmdArg(2, team, sizeof(team));
	int client = Find(wanted);
	if (client != 0)
	{
		ChangeClientTeam(client, StringToInt(team));
		LogMessage("TEAM %d %N=%d", Now(), client, GetClientTeam(client));
	}
	return Plugin_Handled;
}

int Find(const char[] wanted)
{
	char name[MAX_NAME_LENGTH];
	for (int client = 1; client <= MaxClients; client++)
	{
		if (IsClientInGame(client) && GetClientName(client, name, sizeof(name)) && StrContains(name, wanted) == 0)
		{
			return client;
		}
	}
	return 0;
}

int Now()
{
	return RoundToFloor(GetGameTime() * 10.0);
}

/* --------------------------------- events -------------------------------- */

public Action Event_Start(Event event, const char[] name, bool dontBroadcast)
{
	LogMessage("ROUND %d start %d", Now(), ++g_iRound);
	return Plugin_Continue;
}

public void Event_Win(Event event, const char[] name, bool dontBroadcast)
{
	LogMessage("WIN %d team %d", Now(), event.GetInt("team"));
}

public void Event_Death(Event event, const char[] name, bool dontBroadcast)
{
	int client = GetClientOfUserId(event.GetInt("userid"));
	if (client != 0 && !(event.GetInt("death_flags") & TF_DEATHFLAG_DEADRINGER))
	{
		LogMessage("DEATH %d %N", Now(), client);
	}
}

public void Event_Spawn(Event event, const char[] name, bool dontBroadcast)
{
	int client = GetClientOfUserId(event.GetInt("userid"));
	if (client != 0 && GetClientTeam(client) != 0) // without a team he only joins
	{
		LogMessage("SPAWN %d %N", Now(), client);
	}
}

/* --------------------------------- texts --------------------------------- */

public Action Message_Hud(UserMsg id, BfRead msg, const int[] players, int count, bool reliable, bool init)
{
	char text[256];
	int color[3];
	msg.ReadByte(); // channel
	float x = msg.ReadFloat(), y = msg.ReadFloat();
	for (int i = 0; i < 9; i++) // two colors with alpha and the effect
	{
		int value = msg.ReadByte();
		if (i < 3)
		{
			color[i] = value;
		}
	}
	for (int i = 0; i < 4; i++) // times
	{
		msg.ReadFloat();
	}
	msg.ReadString(text, sizeof(text));
	TrimString(text);
	if (text[0] == '\0') // clears a text
	{
		return Plugin_Continue;
	}
	ReplaceString(text, sizeof(text), "\n", "|");
	for (int i = 0; i < count; i++)
	{
		LogMessage("HUD %d %N: at %.2f %.2f color %d %d %d: %s", Now(), players[i], x, y, color[0], color[1], color[2], text);
	}
	return Plugin_Continue;
}

/** TextMsg starts with the place, SayText with the author. */
public Action Message_Chat(UserMsg id, BfRead msg, const int[] players, int count, bool reliable, bool init)
{
	msg.ReadByte();
	LogChat(msg, players, count);
	return Plugin_Continue;
}

public Action Message_Chat2(UserMsg id, BfRead msg, const int[] players, int count, bool reliable, bool init)
{
	msg.ReadByte();
	msg.ReadByte();
	LogChat(msg, players, count);
	return Plugin_Continue;
}

/** The codes of the colors become <1> and <7>. */
void LogChat(BfRead msg, const int[] players, int count)
{
	char text[256];
	msg.ReadString(text, sizeof(text));
	ReplaceString(text, sizeof(text), "\x01", "<1>");
	ReplaceString(text, sizeof(text), "\x07", "<7>");
	ReplaceString(text, sizeof(text), "\n", "");
	for (int i = 0; i < count; i++)
	{
		LogMessage("CHAT %d %N: %s", Now(), players[i], text);
	}
}
