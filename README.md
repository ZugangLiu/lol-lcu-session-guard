# LoL LCU Session Guard

一个 Windows 桌面小工具，通过英雄联盟客户端的 LCU API 检测当天实际进入游戏中的局数。默认 daily limit 是 2；当用户结束达到上限的那一局后，会先告警用户，并在 10 秒后关闭游戏相关进程。达到上限后，如果当天再次打开客户端，也会告警并关闭。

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

- 工具只从 `LeagueClientUx.exe` 的 CommandLine 读取 `--app-port` 和 `--remoting-auth-token`，逻辑等价于：

```powershell
Get-CimInstance Win32_Process |
  Where-Object { $_.Name -eq 'LeagueClientUx.exe' } |
  Select-Object -ExpandProperty CommandLine
```

- 连接 LCU 后读取 `/lol-gameflow/v1/gameflow-phase`。
- 只有阶段进入 `InProgress` 时才记为一局。
- 会尽量读取 `/lol-gameflow/v1/session` 里的 `gameId`，避免同一局重复计数。
- 当今日局数达到 `Daily limit`，并且该局从 `InProgress` 结束后，会先弹出告警，并在 10 秒后关闭游戏。
- 达到 `Daily limit` 后，如果当天重新打开客户端并被 LCU 检测到，程序也会告警，并在 10 秒后关闭客户端。
- 计数按本机日期自动在第二天清零。
- 配置和计数保存在 `%LOCALAPPDATA%\LoLSessionGuard`。

## 怎么确认 LCU API 通了

界面底部有几个按钮：

- `Check LCU`：立刻执行一次 LCU 检查。
- `Open log`：用记事本打开运行日志。
- `Copy diag`：把最近一次诊断复制到剪贴板。
- `Close game now`：手动立即关闭配置里的游戏/客户端相关进程。
- `Enable startup`：开启当前用户登录后自动启动。
- `Disable startup`：关闭自动启动。

界面右上方设置区的 `Language` 可以在 English / 中文之间切换，选择后会立即保存。

日志位置：

```text
%LOCALAPPDATA%\LoLSessionGuard\runtime.log
```

## 开机启动

点击 `Enable startup` 后，程序会写入当前用户的注册表启动项：

```text
HKCU\Software\Microsoft\Windows\CurrentVersion\Run\LoLSessionGuard
```

启动项会指向本目录下的 `Start-LoLSessionGuard.vbs`，不会显示 cmd 窗口。因为读取 `LeagueClientUx.exe` 的 CommandLine 需要管理员权限，开机启动后仍会弹出 UAC 授权窗口。

点击 `Disable startup` 会删除这个启动项。

如果 LCU API 调通，日志里会看到类似：

```text
LCU GET /lol-gameflow/v1/gameflow-phase OK: phase=Lobby source=process:12345
LCU diag: CheckedAt=...; LeagueClientUxCount=1; CommandLineSeen=True; Port=xxxxx; TokenFound=True; Endpoint=/lol-gameflow/v1/session; HttpOk=True; Phase=Lobby; GameId=; Error=
```

关键看这几个字段：

- `LeagueClientUxCount=1`：找到了 `LeagueClientUx.exe`。
- `IsAdmin=True`：程序正在管理员权限下运行。
- `CommandLineSeen=True`：拿到了进程命令行。
- `Port=xxxxx` 和 `TokenFound=True`：解析到了 LCU 端口和 token。
- `HttpOk=True`：LCU API 调用成功。
- `Phase=...`：当前客户端阶段。

## 关于国服客户端

国服客户端通常还会带有腾讯/WeGame 相关进程，进程名可能随版本、启动器和分区变化。工具默认从正在运行的 `LeagueClientUx.exe` 进程发现 LCU 连接信息。

超限时默认尝试关闭这些进程：

```text
LeagueClient
LeagueClientUx
LeagueClientUxRender
League of Legends
Client
TQMCenter
TenioDL
```

这些进程名现在作为内置默认值使用，不再显示在主界面里。

## “关闭进程”和“阻断网络”

推荐使用默认的“Close game processes”。“Block game network”会尝试给游戏可执行文件添加 Windows 防火墙出站阻断规则，需要以管理员身份运行。

如果没有管理员权限，工具会自动退回到关闭游戏进程。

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

