# LoL LCU Session Guard

[English README](README.en.md)

一个 Windows 桌面小工具，通过英雄联盟客户端的 LCU API 检测当天实际进入游戏中的局数。默认 daily limit 是 2；当用户结束达到上限的那一局后，会先告警用户，并在 10 秒后关闭游戏相关进程。达到上限后，如果当天再次打开客户端，也会告警并关闭。

## 客户端兼容性

本工具目前主要按 **国服 / 腾讯 WeGame 启动环境** 开发和验证。

它依赖的是 Riot League Client 的本地 LCU API，而不是国服专有接口。因此只要客户端进程中存在：

```text
LeagueClientUx.exe
--app-port
--remoting-auth-token
```

理论上也可以用于其他 Riot 官方服务器客户端，例如 EUW、EUNE、NA、JP 等。其他服务器通常没有 WeGame / Tencent 相关进程，但 LCU API 机制大体一致。

注意：其他服务器客户端尚未逐一测试。如果你在非国服环境使用，建议先点 `Check LCU`，确认日志里出现 `HttpOk=True` 和正确的 `Phase`。

## 运行

推荐双击这个静默启动器，只显示操作面板，不显示 cmd 窗口：

```text
Start-LoLSessionGuard.vbs
```

也可以双击 bat 调试启动问题：

```text
Start-LoLSessionGuard.bat
```

这个 bat 会自动请求管理员权限。必须管理员运行，否则 Windows 可能只返回进程名，拿不到 `LeagueClientUx.exe` 的 `CommandLine`，也就无法解析 LCU token。

如果启动失败，窗口不会再立刻消失，会停留错误提示。详细日志在：

```text
%LOCALAPPDATA%\LoLSessionGuard\runtime.log
```

## 工作方式

- 工具只从 `LeagueClientUx.exe` 的 CommandLine 读取 `--app-port` 和 `--remoting-auth-token`。
- 连接 LCU 后读取 `/lol-gameflow/v1/gameflow-phase`。
- 只有阶段进入 `InProgress` 时才记为一局。
- 会尽量读取 `/lol-gameflow/v1/session` 里的 `gameId`，避免同一局重复计数。
- 当今日局数达到 `Daily limit`，并且该局从 `InProgress` 结束后，会先弹出告警，并在 10 秒后关闭游戏。
- 达到 `Daily limit` 后，如果当天重新打开客户端并被 LCU 检测到，程序也会告警，并在 10 秒后关闭客户端。
- 计数按本机日期自动在第二天清零。
- 配置和计数保存在 `%LOCALAPPDATA%\LoLSessionGuard`。

命令行发现逻辑等价于：

```powershell
Get-CimInstance Win32_Process |
  Where-Object { $_.Name -eq 'LeagueClientUx.exe' } |
  Select-Object -ExpandProperty CommandLine
```

## 界面

界面支持 English / 中文。使用右上角的 `Language` 下拉框切换，选择后会立即保存。

常用按钮：

- `Check LCU`：立刻执行一次 LCU 检查。
- `Open log`：用记事本打开运行日志。
- `Copy diag`：把最近一次诊断复制到剪贴板。
- `Close game now`：手动立即关闭配置里的游戏/客户端相关进程。
- `Enable startup`：开启当前用户登录后自动启动。
- `Disable startup`：关闭自动启动。

## 开机启动

点击 `Enable startup` 后，程序会写入当前用户的注册表启动项：

```text
HKCU\Software\Microsoft\Windows\CurrentVersion\Run\LoLSessionGuard
```

启动项会指向本目录下的 `Start-LoLSessionGuard.vbs`，不会显示 cmd 窗口。因为读取 `LeagueClientUx.exe` 的 CommandLine 需要管理员权限，开机启动后仍会弹出 UAC 授权窗口。

点击 `Disable startup` 会删除这个启动项。

## 诊断

日志位置：

```text
%LOCALAPPDATA%\LoLSessionGuard\runtime.log
```

如果 LCU API 调通，日志里会看到类似：

```text
LCU GET /lol-gameflow/v1/gameflow-phase OK: phase=Lobby source=process:12345
LCU diag: CheckedAt=...; IsAdmin=True; LeagueClientUxCount=1; CommandLineSeen=True; Port=xxxxx; TokenFound=True; Endpoint=/lol-gameflow/v1/session; HttpOk=True; Phase=Lobby; GameId=; Error=
```

关键看这几个字段：

- `IsAdmin=True`：程序正在管理员权限下运行。
- `LeagueClientUxCount=1`：找到了 `LeagueClientUx.exe`。
- `CommandLineSeen=True`：拿到了进程命令行。
- `Port=xxxxx` 和 `TokenFound=True`：解析到了 LCU 端口和 token。
- `HttpOk=True`：LCU API 调用成功。
- `Phase=...`：当前客户端阶段。

## 国服相关

国服客户端通常还会带有腾讯 / WeGame 相关进程，进程名可能随版本、启动器和分区变化。超限时默认尝试关闭这些进程：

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

这些进程名现在作为内置默认值使用，不再显示在主界面里。

## 关闭方式

推荐使用默认的：

```text
Close game processes
```

可选：

```text
Block game network
```

`Block game network` 会尝试给游戏可执行文件添加 Windows 防火墙出站阻断规则，需要以管理员身份运行。如果没有管理员权限或无法解析游戏可执行文件路径，工具会退回到关闭游戏进程。

## LCU 阶段

LCU 的 `/lol-gameflow/v1/gameflow-phase` 常见返回值包括：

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

本工具只把 `InProgress` 视为一局已经开始。

