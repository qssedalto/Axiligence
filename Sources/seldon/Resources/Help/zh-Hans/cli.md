# 命令行与自动化

## 命令行入口

Axiligence 源自 Seldon，可通过终端、脚本或快捷指令的「运行 Shell 脚本」调用设备端模型。此方式不会启用 ChatGPT 系统扩展。

如果没有设置 PATH，可使用个人应用程序目录内的可执行文件。安装位置不同时请调整路径。

~~~sh
"$HOME/Applications/Axiligence.app/Contents/MacOS/Axiligence" --help
~~~

下列示例假定 dist/bin 下的两个入口已在 PATH 中。旧脚本可继续使用 seldon。

## 帮助与授权检查

~~~sh
axiligence --help
seldon --help
axiligence --pcc-status
~~~

## 单次文本生成

~~~sh
axiligence --prompt "创作一首关于宇宙的诗歌"
~~~

## 连续终端对话

~~~sh
seldon --cli
~~~

## 设置采样温度

~~~sh
axiligence --cli --temperature 0.7 --system "请用中文回答"
~~~

## 加载工具配置

在包含配置文件和工具脚本的目录中运行。CLI 可执行 YAML 指定的程序，请仅加载你信任的配置。

~~~sh
axiligence --cli --tools tools.example.yaml
~~~
