OPS HARNESS 岗位控制台（Windows 10 x64）

一、运行
1. 直接双击 OpsHarnessConsole.exe；
2. 首次启动进入「配置」页；
3. 填写 Linux 控制面地址（例如 http://10.0.0.12:8787）、租户、令牌、岗位/工位；
4. 点击「测试连接」，再点击「应用并重连」；
5. 配置会保存到本机，之后启动直接进入运维控制台。

二、安装到本机
双击 install.bat，程序会复制到：
  %LOCALAPPDATA%\OpsHarness
并在桌面和开始菜单创建 OPS HARNESS 快捷方式。

三、说明
- 此客户端连接远程 Linux 控制面，不在 Windows 本机运行控制面；
- 本机配置文件：%APPDATA%\ops-harness\console.json
- 完整 AI 修改清单与配置索引：同目录 CONFIG-INDEX.md
- 接手与交付说明、Linux 指令表：docs 目录
- 令牌默认保存在本机配置文件中，请不要把配置文件放到共享目录；
- 日志、任务、资产、监控等数据均来自远程 Linux 控制面；
- 如果连接失败，先在命令行测试：
    curl http://控制面IP:8787/api/auth

四、卸载
删除 %LOCALAPPDATA%\OpsHarness 和桌面快捷方式即可。
