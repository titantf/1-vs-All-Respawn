#!/bin/bash
# Runs the plugin on a real, empty TF2 server with bots and looks at who comes back, when, and what everyone reads.
# .github/workflows/live-test.yml runs it as root on a throwaway GitHub-hosted runner.
#
#   live-test.sh <out dir>
#
# Four RED and two BLU bots stand still in rounds of the Arena mode. A second plugin (tools/respawntest.sp) kills them
# on command and writes deaths, spawns and texts to the log. The plugin is loaded in the middle of a round, unloaded,
# loaded again and taken through a map change, each time while somebody waits. Then twelve bots fight a real round.
# Every check must pass and SourceMod must have logged no error. What did not run counts as failed.
set -euo pipefail
[[ ${GITHUB_ACTIONS:-} == true && $(id -u) == 0 && ! -e /srv/tf2 ]] || { echo "only as root on a fresh GitHub-hosted runner"; exit 2; }
OUT=$1 MAP=arena_lumberyard NEXT=arena_badlands
ROOT=$(cd "$(dirname "$0")/.." && pwd)
# live-test.yml reads these two as well
SM_URL=https://sm.alliedmods.net/smdrop/1.12/sourcemod-1.12.0-git7265-linux.tar.gz
SM_SHA=10e91e2baf0417eb8ee1d2a378f2fc7e4375741fb823773f89f80ce85b277e49
T=/srv/tf2 SRV=/srv/tf2/server TF=/srv/tf2/server/tf
SM=$TF/addons/sourcemod
FIFO=/run/console LOG=/var/log/srcds.log
say() { echo; echo "=== $*"; }
note() { echo "$(date -u +%H:%M:%S) $*" | tee -a /tmp/summary; }
smlog() { cat $SM/logs/L*.log 2>/dev/null | tr -d '\r' || true; }
errors() { cat $SM/logs/errors_*.log 2>/dev/null | tr -d '\r' || true; }
keep() {
	mkdir -p "$OUT"; cp $LOG "$OUT/console.log" 2>/dev/null || true; smlog >"$OUT/sourcemod.log"; errors >"$OUT/errors.log"; chmod -R a+rX "$OUT"
	{ echo '```'; cat /tmp/summary; echo '```'; } >>"$GITHUB_STEP_SUMMARY"
}
die() { note "FAILED: $*"; smlog | tail -n 40; errors | tail -n 20; tail -n 40 $LOG 2>/dev/null || true; keep; exit 1; }
as_tf2() { runuser -u tf2 -- env HOME=$T "$@"; }
get() { # url, sha256, file
	curl -fsSL --retry 3 -o "$3" "$1"
	echo "$2  $3" | sha256sum -c --quiet || { echo "$1 is not the pinned file"; exit 1; }
}
: >/tmp/summary

say "packages and TF2 (app 232250)"
export DEBIAN_FRONTEND=noninteractive
rm -rf /usr/share/dotnet /usr/local/lib/android /opt/ghc /opt/hostedtoolcache/CodeQL	# room for the game
dpkg --add-architecture i386
apt-get -o DPkg::Lock::Timeout=300 -o Acquire::Retries=3 update -qq
apt-get -o DPkg::Lock::Timeout=300 -o Acquire::Retries=3 install -y -qq lib32gcc-s1 lib32stdc++6 libcurl4-gnutls-dev:i386 libtinfo5:i386 libncurses5:i386 libsdl2-2.0-0:i386 >/dev/null
useradd -m -d $T -s /bin/bash tf2
as_tf2 mkdir -p $T/steamcmd $T/.steam/sdk32
curl -fsSL --retry 3 https://steamcdn-a.akamaihd.net/client/installer/steamcmd_linux.tar.gz | as_tf2 tar -xz -C $T/steamcmd
for _ in 1 2 3; do
	as_tf2 $T/steamcmd/steamcmd.sh +force_install_dir $SRV +login anonymous +app_update 232250 +quit >/tmp/steamcmd.log 2>&1 && [[ -f $TF/steam.inf ]] && break
	sleep 15
done
[[ -f $TF/steam.inf ]] || { tail -n 30 /tmp/steamcmd.log; die "no TF2"; }
as_tf2 ln -sf $T/steamcmd/linux32/steamclient.so $T/.steam/sdk32/steamclient.so
grep PatchVersion $TF/steam.inf
for map in $MAP $NEXT; do [[ -f $TF/maps/$map.bsp ]] || die "the game has no $map"; done

say "SourceMod and this plugin"
get https://mms.alliedmods.net/mmsdrop/2.0/mmsource-2.0.0-git1286-linux.tar.gz 3813528baf8de57a9ff9417785c788c54ba0d56e10d2a9712a447bee2b53a05a /tmp/mm.tar.gz
get $SM_URL $SM_SHA /tmp/sm.tar.gz
tar -xzf /tmp/mm.tar.gz -C $TF
tar -xzf /tmp/sm.tar.gz -C $TF
chmod +x $SM/scripting/spcomp64
# Not among the plugins yet: it is loaded later, in the middle of a round
$SM/scripting/spcomp64 "$ROOT/scripting/respawn.sp" -i"$SM/scripting/include" -o/tmp/respawn.smx -E || die "the plugin does not compile"
$SM/scripting/spcomp64 "$ROOT/tools/respawntest.sp" -i"$SM/scripting/include" -o$SM/plugins/respawntest.smx -E || die "the test plugin does not compile"
rm -f $SM/plugins/{nextmap,randomcycle,rockthevote,nominations,mapchooser}.smx
cp "$ROOT"/translations/*.phrases.txt $SM/translations/
mkdir -p $SM/logs $TF/cfg/sourcemod
chown -R tf2:tf2 $TF/addons $TF/cfg
printf '%s\n' 'hostname "respawn test"' 'sv_lan 1' 'sv_cheats 1' 'mp_timelimit 0' 'mp_winlimit 0' 'mp_maxrounds 0' \
	'mp_waitingforplayers_time 10' 'mp_bonusroundtime 8' 'mp_idledealmethod 0' 'mp_autoteambalance 0' 'mp_teams_unbalance_limit 0' \
	'mp_scrambleteams_auto 0' 'tf_bot_quota 0' 'tf_bot_reevaluate_class_in_spawnroom 0' 'tf_bot_keep_class_after_death 1' 'tf_arena_use_queue 0' 'tf_arena_first_blood 0' 'tf_arena_max_streak 100' \
	'tf_allow_server_hibernation 0' 'log on' 'sv_logecho 1' 'sv_logfile 0' >$TF/cfg/server.cfg

mkfifo $FIFO; : >$LOG
exec 9<>$FIFO
send() { echo "$1" >&9; }
alive() { pgrep -x srcds_linux >/dev/null; }
BAD=0 CHECKS=0 FROM=0
judge() { # what, 1 when it is right
	CHECKS=$((CHECKS + 1))
	if (($2)); then note "ok: $1"; else note "WRONG: $1"; BAD=$((BAD + 1)); fi
}
begin() { FROM=$(smlog | wc -l); } # from here on, "new" has what comes next
new() { smlog | tail -n "+$((FROM + 1))" | sed 's/^L [^[]*\[respawntest\.smx\] //' || true; }
count() { new | grep -cE -- "$1" || true; }
wait_new() { # seconds, text
	local end=$((SECONDS + $1))
	while ((SECONDS < end)); do
		(($(count "$2") == 0)) || return 0
		alive || die "the server stopped"
		sleep 1
	done
	return 1
}
when() { new | awk -v event="$1" -v name="$2" '$1 == event && $3 == name && !at { at = $2 } END { print at + 0 }'; } # tenths of a second
back() { # what, event or MARK to count from, its name, who comes back, seconds it must take
	local from to
	from=$(when "$2" "$3") to=$(when SPAWN "$4")
	((from > 0)) || die "$1: no $2 of $3"
	judge "$1: $4 is back after $((to > 0 ? to - from : 0)) tenths of a second, $5 seconds are right" "$((to >= from + $5 * 10 - 8 && to <= from + $5 * 10 + 15))"
}
stays() { # what, who must stay dead. He must have died since "begin"
	(($(when DEATH "$2") > 0)) || die "$1: $2 did not die"
	judge "$1: $2 stays dead" "$(($(when SPAWN "$2") == 0))"
}
saw() { judge "$1" "$(($(count "$2") > 0))"; }
never() { local n; n=$(count "$2"); judge "$1 ($n)" "$((n == 0))"; }
setting() { send "sm_1vA_$1 \"$2\""; sleep 1; }
kill_bot() { send "rt_kill $1"; sleep 0.5; }
state() { send rt_state; sleep 2; smlog | grep -o 'STATE .*' | tail -n 1 || true; }
TAG='(<1>)*<7>CCCCCC\[VSH\]<7>FFFFFF' # the default tag with its two colors
FULL='STATE fight yes, red 4 of 4, blue 2 of 2'
next_round() { # BLU dies, and the next round starts with everyone
	local now
	begin
	kill_bot Boss; kill_bot Brute
	wait_new 20 '^WIN ' || die "the round did not end"
	sleep 2
	for bot in Ann Ben Cal Dora; do send "rt_team $bot 2"; done
	for bot in Boss Brute; do send "rt_team $bot 3"; done
	wait_new 90 '^ROUND ' || die "no new round"
	sleep 1; now=$(state)
	[[ $now == "$FULL" ]] || die "the new round is not as it should be: $now"
}

say "the server"
cd $SRV
# script gives the server a terminal, so its output reaches the log at once
setsid script -qfc "setpriv --reuid=tf2 --regid=tf2 --init-groups env HOME=$T LD_LIBRARY_PATH=.:bin ./srcds_linux -game tf -console -norestart -insecure -nohltv -port 27015 +ip 0.0.0.0 +sv_lan 1 +maxplayers 24 +map $MAP" /dev/null <$FIFO >>$LOG 2>&1 &
for _ in {1..30}; do alive && break; sleep 1; done # it takes a moment to start
end=$((SECONDS + 240))
until [[ $(state) == STATE* ]]; do alive || die "the server stopped"; ((SECONDS < end)) || die "the test plugin did not start"; done
# The bots stand still and leave each other alone, and nobody can win with the control point
for line in 'nb_blind 1' 'nb_player_stop 1' 'tf_arena_override_cap_enable_time 600'; do send "$line"; done
for bot in 'scout red noquota "Ann"' 'soldier red noquota "Ben"' 'medic red noquota "Cal 5%d"' 'pyro red noquota "Dora"' \
	'heavyweapons blue noquota "Boss"' 'soldier blue noquota "Brute"'; do send "tf_bot_add 1 $bot"; done
sleep 5; send 'mp_waitingforplayers_cancel 1'
end=$((SECONDS + 150))
until [[ $(state) == 'STATE fight yes'* ]]; do alive || die "the server stopped"; ((SECONDS < end)) || die "no round started"; done
[[ $(state) == "$FULL" ]] || next_round # some joined too late for the first one

say "the game without the plugin"
begin; kill_bot Ann; sleep 5
stays "no plugin" Ann

say "loaded in the middle of a round, default settings"
CFG=$TF/cfg/sourcemod/1vsall-respawn.cfg
[[ ! -e $CFG ]] || die "there is a settings file already"
install -o tf2 -g tf2 -m 644 /tmp/respawn.smx $SM/plugins/respawn.smx
begin; send 'sm plugins load respawn'; sleep 3
WROTE=$(grep -c '^sm_1vA_' $CFG || true)
judge "the plugin wrote $WROTE settings to its file, 18 are right" "$((WROTE == 18))"
setting respawntime 3; setting respawnperplayertime 0
kill_bot Ben; sleep 7
stays "sm_1vA_bots 0" Ben
never "texts for a bot that does not come back" '^HUD [0-9]+ Ben:'

say "loaded again with settings from the file, two are dead already"
for pair in 'bots 1' 'respawntime 6' 'respawnperplayertime 2' 'introtime 4' 'preparetime 5' 'hud_color 255 128 0'; do
	sed -i -E "s/^sm_1vA_${pair%% *} .*/sm_1vA_${pair%% *} \"${pair#* }\"/" $CFG
	grep -qx "sm_1vA_${pair%% *} \"${pair#* }\"" $CFG || die "could not change ${pair%% *} in the file"
done
begin; send 'rt_mark load'; send 'sm plugins reload respawn'; sleep 19
back "dead before the plugin" MARK load Ann 14
back "dead before the plugin" MARK load Ben 14

say "a round: who comes back, when, and what everyone reads"
next_round
judge "the chat says the wait once" "$(($(count "^CHAT [0-9]+ Boss: $TAG Players respawn 14 seconds after they die this round\.$") == 1))"
begin; send 'rt_name Cal'; wait_new 10 '^NAME ' || die "no Cal"
CAL=$(new | sed -n 's/^NAME Cal=//p' | head -n 1)
note "the game calls him: $CAL"
CALRE=$(sed 's/[][\.*^$()+?{}|]/\\&/g' <<<"$CAL")
begin; kill_bot Cal; sleep 3; kill_bot Ann; kill_bot Brute; sleep 18
back "after a death" DEATH Cal Cal 14
back "after a death" DEATH Ann Ann 14
stays "the other team" Brute
TEXT="^HUD [0-9]+ $CALRE: at -1\.00 -1\.00 color 255 128 0:"
saw "text at the start of the wait" "$TEXT You will respawn in 14 seconds\.$"
saw "countdown" "$TEXT Respawning in 00:0[6-9]$"
saw "last seconds" "$TEXT Prepare to respawn in 00:0[1-5]$"
never "the countdown before its time" 'Respawning in 00:1[1-4]$'
saw "text when back" "$TEXT You have respawned\.$"
saw "the list, soonest first" "^HUD [0-9]+ Boss: at 0\.01 0\.01 color 255 128 0: $CALRE - 00:[0-9]{2}\|Ann - 00:[0-9]{2}$"
judge "the chat says who is back" "$(($(count "^CHAT [0-9]+ Boss: $TAG $CALRE has respawned!$") == 1))"
begin; sleep 3
never "texts when nobody waits" '^HUD '

say "sm_1vA_respawns and sm_1vA_leaderboards"
setting respawns 1; setting leaderboards 0
begin; kill_bot Cal; kill_bot Dora; sleep 18
stays "his second death with respawns 1" Cal
back "her first death with respawns 1" DEATH Dora Dora 14
saw "the chat tells him" "^CHAT [0-9]+ $CALRE: .*You have used all your respawns for this round\."
never "lists with leaderboards 0" '^HUD [0-9]+ Boss:'
setting respawns 0; setting leaderboards 1

say "other teams, and leaving"
next_round
begin; kill_bot Ann; kill_bot Ben; sleep 1
send 'rt_team Ann 1'; send 'rt_team Ben 1'; sleep 3; send 'rt_team Ben 2'; sleep 14
(($(count '^TEAM [0-9]+ Ann=1$') > 0 && $(count '^TEAM [0-9]+ Ben=1$') > 0 && $(count '^TEAM [0-9]+ Ben=2$') > 0)) || die "the bots did not change the team"
stays "with the spectators" Ann
back "with the spectators for 3 seconds" DEATH Ben Ben 14
begin; kill_bot Dora; sleep 2
(($(when DEATH Dora) > 0)) || die "Dora did not die"
send 'tf_bot_kick "Dora"'; sleep 1
begin; send 'tf_bot_add 1 pyro red noquota "Dora"'; sleep 2
send 'rt_name Dora'; wait_new 10 '^NAME Dora=Dora$' || die "no new Dora"
sleep 15
never "texts for somebody new in the place of a player who waited" '^HUD [0-9]+ Dora:|Dora has respawned'

say "turned off and on during a wait"
next_round
begin; kill_bot Ben; sleep 3; setting enabled 0; sleep 14
stays "enabled 0" Ben
begin; send 'rt_mark on'; setting enabled 1; sleep 18
back "enabled 1" MARK on Ben 14

say "the round ends during a wait, and sm_1vA_minplayers"
begin; kill_bot Ann; sleep 2
saw "she waits" '^HUD [0-9]+ Ann: .*You will respawn'
setting minplayers 5
next_round
AFTER=$(new | sed -n '/^WIN /,$p' | grep -cE '^HUD |has respawned' || true)
judge "texts after the end of the round ($AFTER)" "$((AFTER == 0))"
never "the chat says a wait with too few players" 'Players respawn'
begin; kill_bot Ann; sleep 17
stays "minplayers 5 with 4 players" Ann
setting minplayers 2

say "sm_1vA_team 3"
setting team 3
next_round
begin; kill_bot Brute; kill_bot Ann; sleep 14
back "BLU" DEATH Brute Brute 10
stays "RED" Ann
setting team 2

say "unloaded during a wait, then loaded"
next_round
begin; kill_bot Ann; sleep 3
send 'sm plugins unload respawn'; sleep 15
stays "unloaded" Ann
begin; send 'rt_mark again'; send 'sm plugins load respawn'; sleep 19
back "loaded again" MARK again Ann 14

say "a map change during a wait, then rounds with twelve bots on $NEXT"
begin; kill_bot Ben; sleep 2
(($(when DEATH Ben) > 0)) || die "Ben did not die"
before=$(smlog | grep -c -- '-------- Mapchange to' || true)
send 'tf_arena_override_cap_enable_time -1'
send "changelevel $NEXT"
end=$((SECONDS + 180))
until (($(smlog | grep -c -- '-------- Mapchange to' || true) > before)); do alive || die "the server stopped at the map change"; ((SECONDS < end)) || die "no map change"; sleep 2; done
FROM=$(smlog | grep -n -- '-------- Mapchange to' | tail -n 1 | cut -d : -f 1)
sleep 10; send 'tf_bot_kick all'; send 'nb_blind 0'; send 'nb_player_stop 0'; sleep 2
for team in red blue; do
	for class in scout soldier heavyweapons demoman medic pyro; do send "tf_bot_add 1 $class $team noquota"; done
done
sleep 5; send 'mp_waitingforplayers_cancel 1'
wait_new 150 '^ROUND ' || die "no round started on $NEXT"
EARLY=$(new | sed '/^ROUND /,$d' | grep -cE '^HUD |has respawned' || true)
judge "texts and respawns from the old map ($EARLY)" "$((EARLY == 0))"
send 'host_timescale 3' # the server is idle most of the time
BACK=0
for round in 1 2 3; do
	wait_new 600 '^WIN ' || die "no round ended in 10 minutes"
	BACK=$(new | sed -n '/^ROUND /,/^WIN /p' | sed -nE 's/^CHAT ([0-9]+) [^<]*<.*FFFFFF (.*) has respawned!$/\1 \2/p' | sort -u | wc -l)
	note "round $round on $NEXT: $BACK times somebody came back, $(new | grep -m 1 -o 'WIN .*' || true)"
	((BACK == 0 && round < 3)) || break
	begin; wait_new 120 '^ROUND ' || die "no new round on $NEXT"
done
send 'host_timescale 1'
judge "players came back in a real fight ($BACK)" "$((BACK > 0))"

say "unloaded and loaded with everyone on, then everyone leaves"
send 'sm plugins unload respawn'; sleep 5
send 'sm plugins load respawn'; sleep 20
send 'tf_bot_kick all'; sleep 5
alive || die "the server stopped"
ERRORS=$(errors | grep -c . || true)
judge "$ERRORS lines in SourceMod's error log" "$((ERRORS == 0))"
((BAD == 0)) || die "$BAD of $CHECKS checks are wrong"
note "all $CHECKS checks are right"
keep
say "PASSED"
send quit
