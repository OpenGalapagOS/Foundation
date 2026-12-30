# AGENTS.md

Guidance for working in this repository.

## Rules

The rules are those of GalapagOS and of DSX. Read both first, all of them:

- [`AGENTS.md` on the `develop` branch of `OpenGalapagOS/GalapagOS`](https://github.com/OpenGalapagOS/GalapagOS/blob/develop/AGENTS.md)
- [`AGENTS.md` on the `develop` branch of `thisisthepy/desktop-subsystem-for-everything`](https://github.com/thisisthepy/desktop-subsystem-for-everything/blob/develop/AGENTS.md)

The requirements (`O-FR-*`, `O-NFR-*`), the decisions, the plan and its stages (`G*`) are in GalapagOS's
documents. This file has only what is different here.

## Branches

`main` and `develop`, and no others that stay. Work happens on `develop`, and `main` gets it through a
pull request.

## What to know before a change

- Stage G5, and G7 for CFNetwork. O-FR-10 is the requirement, and the network part of O-FR-9.
- **Not a fork.** The sources are pinned in GalapagOS and patched here. Offer a patch upstream when it
  is of use there.
- **An app is bound to the names and the class layouts**, not only to the interface. A test compares them.
- **Foundation passes on CoreAutoLayout's names**, and CoreAutoLayout uses Foundation. So the two
  repositories cannot be built one whole after the other: the order is by library.
- **Darling's CFNetwork must not be used**: its licences are mixed. What to start from is an open question
  in GalapagOS's `PROJECT.md`.
- **Versions are pinned in GalapagOS** (`systems/versions.toml`), those of the sources and that of this
  repository. Nothing is pinned here.
- **Fetched sources and build outputs stay out of git**, in `.scratch/` and `build/`.
- **What belongs here and what does not** is in the README, under "Where it ends". A change that moves
  that line is made in GalapagOS's documents first.
