# LoL LCU Session Guard

[中文 README](README.zh-CN.md)

A small Windows desktop tool that counts how many League of Legends games you have played today through the local League Client LCU API.

The default daily limit is `2`. After the game that reaches the daily limit ends, the app warns the user and closes the League client/game processes after 10 seconds. If the client is opened again later on the same day after the limit has been reached, the app warns again and closes it after 10 seconds.

## Client Compatibility

This project was mainly developed and tested against the **Chinese League of Legends client launched through Tencent WeGame**.

It uses the local Riot League Client LCU API, not a CN-only API. Therefore, it should also work with other official Riot server clients, such as EUW, EUNE, NA, JP, and similar regions, as long as the running client exposes:

```text
LeagueClientUx.exe
--app-port
--remoting-auth-token
```

Non-CN clients usually do not have WeGame / Tencent-related processes, but the LCU API mechanism is generally the same.

Other regions have not been exhaustively tested. If you use this outside the CN client, click `Check LCU` first and verify that the log shows `HttpOk=True` and a valid `Phase`.

## How To Run

Recommended launcher:

```text
Start-LoLSessionGuard.vbs
```

This starts the WinForms control panel without showing a command prompt window.

For debugging startup issues, you can also run:

```text
Start-LoLSessionGuard.bat
```

The app needs administrator privileges to read `LeagueClientUx.exe` command-line arguments. Without administrator privileges, Windows may expose the process name but hide `CommandLine`, which prevents the app from extracting the LCU token.

If startup fails, check:

```text
%LOCALAPPDATA%\LoLSessionGuard\runtime.log
```

## How It Works

- Reads `--app-port` and `--remoting-auth-token` from `LeagueClientUx.exe` `CommandLine`.
- Authenticates to the local LCU API with Basic Auth using `riot:<token>`.
- Calls `/lol-gameflow/v1/gameflow-phase`.
- Counts a game only when the phase enters `InProgress`.
- Uses `/lol-gameflow/v1/session` and `gameData.gameId` when available to avoid double-counting the same game.
- When the game that reaches `Daily limit` ends, warns the user and closes the client/game after 10 seconds.
- If the daily limit has already been reached and the client is opened again on the same day, warns and closes it after 10 seconds.
- Resets the counter automatically when the local date changes.
- Stores config and state under `%LOCALAPPDATA%\LoLSessionGuard`.

The command-line discovery logic is equivalent to:

```powershell
Get-CimInstance Win32_Process |
  Where-Object { $_.Name -eq 'LeagueClientUx.exe' } |
  Select-Object -ExpandProperty CommandLine
```

## UI

The UI supports English and Chinese. Use the `Language` selector in the top-right area.

Useful buttons:

- `Check LCU`: run an immediate LCU health check.
- `Open log`: open the runtime log in Notepad.
- `Copy diag`: copy the latest diagnostic summary.
- `Close game now`: manually close configured League client/game processes.
- `Enable startup`: start automatically when the current Windows user logs in.
- `Disable startup`: remove the startup entry.

## Startup

`Enable startup` writes the following current-user Run entry:

```text
HKCU\Software\Microsoft\Windows\CurrentVersion\Run\LoLSessionGuard
```

The entry points to `Start-LoLSessionGuard.vbs`, so no command prompt window is shown. Because administrator privileges are needed to read `LeagueClientUx.exe` `CommandLine`, Windows will still show a UAC prompt when the app starts.

## Diagnostics

Runtime log:

```text
%LOCALAPPDATA%\LoLSessionGuard\runtime.log
```

If LCU works, you should see something like:

```text
LCU GET /lol-gameflow/v1/gameflow-phase OK: phase=Lobby source=process:12345
LCU diag: CheckedAt=...; IsAdmin=True; LeagueClientUxCount=1; CommandLineSeen=True; Port=xxxxx; TokenFound=True; Endpoint=/lol-gameflow/v1/session; HttpOk=True; Phase=Lobby; GameId=; Error=
```

Important fields:

- `IsAdmin=True`: the app is running with administrator privileges.
- `LeagueClientUxCount=1`: `LeagueClientUx.exe` was found.
- `CommandLineSeen=True`: the process command line was readable.
- `Port=xxxxx` and `TokenFound=True`: the LCU port and token were parsed.
- `HttpOk=True`: the LCU API call succeeded.
- `Phase=...`: current gameflow phase.

## CN Client Notes

The Chinese client often has Tencent / WeGame-related processes. By default, when the limit is reached, the tool tries to close:

```text
LeagueClient
LeagueClientUx
LeagueClientUxRender
League of Legends
LeagueCrashHandler64
Client
RiotClientServices
tcls_core
wegame
wegame_env
icreateLol
LolAICoach
TQMCenter
TenioDL
```

These process names are built-in defaults and are not shown in the main UI.

## Close Modes

Default mode:

```text
Close game processes
```

Optional mode:

```text
Block game network
```

Network blocking uses Windows Firewall outbound block rules and requires administrator privileges. If firewall blocking cannot resolve the game executable path, the app falls back to closing processes.

## Gameflow Phases

Common `/lol-gameflow/v1/gameflow-phase` values:

```text
None
Lobby
Matchmaking
ReadyCheck
ChampSelect
GameStart
InProgress
WaitingForStats
PreEndOfGame
EndOfGame
Reconnect
```

This tool only treats `InProgress` as a game that has started.

