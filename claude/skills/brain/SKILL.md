---
name: brain
description: Save a note to the user's Brain, their personal vault of Markdown notes — a memory, a work achievement for the CV, or a reference note. Use when the user asks to keep something ("guarda esto", "apunta", "anota este logro", "recuérdalo", "save this") or says yes to a proposal to save. Also to correct or delete a note that is already there.
---

# Brain — writing a note

The Brain is a folder of Markdown notes the user reads in Obsidian. Every note is written for
him to read again months later: in Spanish, in his words, with nothing he did not say.

## 1. Find the Brain

The path is the `Brain:` line of the user-level instructions (`~/.claude/CLAUDE.md`). Check
that the directory exists. When the line is missing or the directory is not there, say so and
ask for the path; a vault is created only where the user says.

## 2. Pick the kind

| Kind | Folder | What it holds |
|---|---|---|
| memoria | `memorias/` | a fact, a decision or a preference of his worth having later; one note per subject |
| logro | `logros/` | something he solved at work, kept for the CV; one note per achievement |
| nota | `notas/<Tema>/` | reference material to consult: a procedure, a cheat sheet, a how-to |

`tareas/` has no format yet: say so when asked to write there. When the kind is unclear, ask.

## 3. Write

- Take the date from `date +%F`.
- Search the folder for a note on the same subject first (`rg -il <término> <carpeta>`). When
  one exists, update it and set `actualizada: <fecha>` in its header; a second note on the same
  subject is created only when the user asks for it.
- Write what he said. A fact the format asks for and he did not give goes under
  `## Por completar` as one line, and you ask for the most useful one, a single question. A
  figure enters a note only from his mouth or from a source you cite in the note.
- A note that refers to another one links it as `[[Título de la otra nota]]`.

### memoria — `memorias/<Título>.md`

```markdown
---
fecha: 2026-12-22
ambito: personal
etiquetas: [energia, casa]
---
# El tema, en pocas palabras

Texto libre: el hecho o la decisión, y el porqué cuando lo dio.
```

`ambito` is `personal` or `trabajo`.

### logro — `logros/<fecha> <título corto en minúsculas>.md`

```markdown
---
fecha: 2026-12-22
empresa: Nombre de la empresa
etiquetas: [rendimiento, asincronia]
cifra: estimada
---
# La línea del CV: qué consiguió, con su cifra si la hay

**Problema.** Qué pasaba y a quién le costaba.

**Ahorro.** Cuánto tiempo o dinero, y a quién.

**Resultado.** Qué cambió, y con qué lo consiguió.
```

`cifra` is `medida`, `estimada` or `sin cifra`. The body is in the first person ("implementé",
"construí"). The Friday ritual is three questions — the problem, the saving, the result — and
each answer fills its paragraph.

### nota — `notas/<Tema>/<Título>.md`

Reuse a topic folder that already exists before creating one. Header with `fecha` and
`etiquetas`; the body is free.

## 4. What stays out of the Brain

- Secrets: passwords, tokens, keys.
- From work: how the employer's business runs inside, client or personal data, and anything a
  CV would not say. A logro tells what he did and the effect it had.

When the request carries any of these, write the note without it and name what was left out.

## 5. After writing

Report in one line: the path of the note and, when there is one, the open gap. To delete a
note, show which one and wait for his yes.
