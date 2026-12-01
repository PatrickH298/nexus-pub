# Security policy

This repository holds the compose files of Nexus's public stacks: among them
the password manager, the certificate authority, Home Assistant and the
router's allow lists. A weakness in them can expose those services.

## Reporting a vulnerability

Please report privately, through GitHub: the repository's **Security** tab,
then **Report a vulnerability**. Do not open a public issue or pull request for
a security problem.

Useful details: the stack and setting concerned, what an attacker can do, and
how to reproduce it against a stack started from this repository.

## Scope

- In scope: the compose files, the step-ca image's Dockerfile, and CI in this
  repository.
- Out of scope: vulnerabilities in the applications themselves; report those
  to their projects. Updates to them arrive here through Renovate.
