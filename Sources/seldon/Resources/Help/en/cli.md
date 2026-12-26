# Command Line and Automation

## Find the executable

Axiligence preserves the Seldon command-line workflow. You can use it from Terminal, scripts or the Run Shell Script action in Shortcuts. This does not connect the ChatGPT extension.

For a personal installation, run the executable directly if the commands are not on your PATH. Adjust the path to match your installation.

~~~sh
"$HOME/Applications/Axiligence.app/Contents/MacOS/Axiligence" --help
~~~

The examples below assume dist/bin is on your PATH. Existing scripts can keep using seldon.

## Help and authorization

~~~sh
axiligence --help
seldon --help
axiligence --pcc-status
~~~

## Generate one response

~~~sh
axiligence --prompt "Write a poem about the universe"
~~~

## Start an interactive session

~~~sh
seldon --cli
~~~

## Set the temperature

~~~sh
axiligence --cli --temperature 0.7 --system "Reply in English"
~~~

## Load a tool configuration

Run this from the folder containing the configuration and scripts. The CLI can run programs specified in YAML. Load only configurations you trust.

~~~sh
axiligence --cli --tools tools.example.yaml
~~~
