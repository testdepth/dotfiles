---
name: handoff
description: Compact the current conversation, clear context, and start the next task in a fresh agent from the handoff.
allowed-tools: Read Write Task
argument-hint: "What will the next session be used for?"
disable-model-invocation: true
---

Write a handoff document summarising the current conversation so a fresh agent can continue the work. Save it to the temporary directory of the user's OS, not the current workspace.

Run this skill only for the exact `/handoff` command. `/cdd:handoff` belongs to the CDD plugin and must use its `cdd_handoff` tool; leave that command for the plugin to handle.

Include a "suggested skills" section in the document, naming which skills the next agent should call the Skill tool for.

Do not duplicate content already captured in other artifacts (specs, plans, ADRs, issues, commits, diffs). Reference them by path or URL instead.

Redact any sensitive information, such as API keys, passwords, or personally identifiable information.

If the user passed arguments, treat them as a description of what the next session will focus on and tailor the doc accordingly.

After saving the document, launch a fresh `general` agent with the Task tool. Instruct it to read the handoff at its absolute path and immediately perform the focus task autonomously in the current workspace. This fresh agent is the context boundary: do not repeat or continue the task in the current context.

After the Task call returns, expose the fresh agent's result to the user. If it completed with a closeout or other final result, print that result in full before the handoff path and fresh task ID; hidden Task output is not a usable continuation boundary. Return only the path and task ID when the fresh task is still running. The handoff is complete only after the fresh agent has launched and every result already available from it is visible in the chat.
