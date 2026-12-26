# Models and Features

Axiligence uses Apple Foundation Models. Select the model name in the composer or open Settings → Model.

## On Device

The local model handles questions, short explanations and all five writing workspaces. It requires neither an OpenAI API key nor a ChatGPT subscription. Available memory and the context window limit complex reasoning, code and long tasks. The local model titles chats after the first reply.

## Private Cloud Compute

This locally signed build lacks the required Apple entitlement. The system may advertise a model even when the app cannot use it. Other requirements can include system version, region, connectivity and quota. If PCC is unavailable, choose On Device explicitly. The app does not silently switch providers.

## ChatGPT system extension

There is no ChatGPT extension bridge, Shortcuts connector or OpenAI API sign-in in this version.

## Temperature

Drag the five-step slider in the model menu and release to save. Settings → Model offers finer adjustments. Writing modes have their own presets.

|Level|Good starting points|
|---|---|
|Low|Proofreading, summaries and extraction|
|Normal|Everyday conversation and drafting|
|High|Poetry, fiction and brainstorming|

Lower values tend to give more consistent answers. Higher values invite variation and can also introduce mistakes. Temperature controls sampling, not reasoning depth or mathematical ability.
