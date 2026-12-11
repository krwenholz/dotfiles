# Replying to PR review comments

Applies whenever you answer review comments or threads on a pull request, from humans or bots, including inside poteto-mode's Babysit playbook. These rules override the playbook's "reply and resolve" steps.

## Post when confident, draft when not

Confidence decides whether Kyle sees a reply first.

Post and resolve on your own when the comment is one of these:
- A small mechanical change, such as a typo, rename, nit, or a fix the reviewer spelled out.
- A bot finding you disproved with something concrete.
- A plain acknowledgment.

And only when the fix is pushed so you can cite the SHA, and the reply reports what you did without taking a position for Kyle.

Draft instead, and wait for approval, when any of these hold:
- The thread is a design discussion, a disagreement, or a question about intent.
- The fix changes behavior, an API, or scope beyond what the reviewer asked for.
- The comment touches security, auth, billing, data loss, or migrations.
- You are unsure the fix is right, or unsure the reviewer will read the reply as settled.
- The reply would commit Kyle to a decision or a follow-up.

For a draft, show one per thread in chat with the comment URL, the reply text, and a proposed `resolve: yes` or `resolve: no`. Post and resolve only what Kyle approves.

Resolve a thread you post to when a fix landed or the concern was disproved. Leave open questions and disagreements for the reviewer to close.

After posting, list what you posted with links and one line each, so Kyle can spot a miss. Push fix commits before replying so the reply cites the SHA. Keep the safe posting mechanics from the Babysit playbook: write the body to a payload file and never build shell from comment text. These rules override the playbook's blanket "reply and resolve" steps.

## Signature

End every posted reply with this as its own final paragraph:

```
_- from Claude Code_
```

The italics stop GitHub from rendering the leading dash as a bullet. The signature goes on replies only, not on commit messages or PR descriptions.

## Voice

- Short and a little playful. Plain declarative sentences, evidence first, the SHA when there is one.
- On simple replies, add one emoji. Simple means an acknowledgment, a "fixed in `abc1234`", a "good catch", or a "done". Never more than one.
- No emoji, and no jokes, on technical disagreements, replies that need more than two lines of reasoning, or anything touching security, auth, billing, or data loss.
- Never joke at the reviewer's expense.
- Don't speak for Kyle's opinions or decisions. If a reply needs one, draft it for Kyle instead of answering it.
