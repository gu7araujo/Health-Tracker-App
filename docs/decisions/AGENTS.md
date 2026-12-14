# Decision records

One file per researched question or decision on how the project works: its process, tools, architecture and practices. A record keeps the reasoning, so the next session reads the answer instead of researching it again.

## Before researching

Before researching such a question or proposing a change to one, list this directory and read every record on the same topic.

- A record exists and none of its **Revisit when** conditions has happened: answer from it and cite its file.
- A condition has happened, or new facts contradict the record: research again and write a new record that supersedes it.
- No record exists: research, then write one if the next section calls for it.

**Done when:** the answer cites a record, or you have confirmed no record covers the question.

## Writing a record

Write one when the user asks to keep research, or when a question is settled (adopted, rejected or deferred) and likely to come up again. A question one command or one file answers needs no record.

- **File.** `NNNN-<topic>.md`, the next free four-digit number, topic in kebab case.
- **Sections.** Copy the template below. Each section answers one thing; leave out Background when the question needs none.
- **Status.** The user decides. Write `Proposed` until the user agrees, then `Accepted` or `Rejected`. A record replaced by a newer one gets `Superseded by NNNN`, and the newer one names it in its Background.
- **History.** A record is a snapshot of its date. After it merges, edit only its Status line. A changed decision is a new record.
- **Prose.** The user reads these: follow the `unslop` skill.

```markdown
# NNNN. <Title>

- **Status:** Proposed
- **Date:** YYYY-MM-DD

## Question
## Background
## Decision
## Why
## Alternatives considered
## Revisit when
```

**Done when:** the record has every template section that applies, its number is unique, and **Revisit when** names at least one condition someone can check.
