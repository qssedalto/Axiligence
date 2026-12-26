# Troubleshooting

## Why is the on-device model unavailable?

Check Mac support, Apple Intelligence settings, the model download, language and region, free storage and available memory. Read the specific status under Settings → Model.

## Why is the cloud model unavailable?

This local build lacks the Apple entitlement. On authorized builds, system support, regional availability, quota and network conditions may also matter. Switch explicitly to On Device.

## Why is a math answer wrong?

The model can miss a domain restriction or use the wrong formula even when arithmetic is correct. Verify assumptions, intermediate steps and the conclusion.

## Why did the model print a tool name?

A reply can imitate a tool call. Look for an activity record and result. Try regenerating and report recurring problems with a reproducible example.

## Why did the reply change language?

Code, terminology and earlier messages can influence the answer. Ask for a language explicitly or set a system prompt under Settings → Model for ordinary chats.

## Why is memory use high?

Local inference, long contexts and rich formatting consume memory. Stop unused tasks, try a fresh chat, close other apps or restart Axiligence. If usage keeps growing, record Activity Monitor measurements when reporting the issue.

## Why will a long document not fit?

Every model has a context limit. Split the source at natural boundaries or shorten it. A character count does not measure tokens.

## Why do answers vary?

Sampling, conversation history and temperature can change a result. Use a lower temperature for more consistent wording.

## Do I need a ChatGPT subscription?

No. The Apple on-device model does not require one. This version has no ChatGPT extension integration.

## Can I work offline?

Once the model is ready, local generation, reading this guide and searching it work offline. Web search, URL fetching and cloud inference require connectivity.
