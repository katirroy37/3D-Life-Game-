# Security Policy

## Supported Versions

| Version | Supported          |
| ------- | ------------------ |
| 1.4.x   | :white_check_mark: |
| < 1.4   | :x:                |

## Reporting a Vulnerability

If you discover a security issue in **3D Life City** (for example, unsafe deserialization in `SaveStore`, native `lifecity_core` GDExtension memory safety issues, or unintended file/network access):

1. **Please do NOT post exploit details in a public GitHub issue.**
2. Open a private vulnerability report via **GitHub Security Advisories** (`https://github.com/katirroy37/3D-Life-Game-/security/advisories/new`) if enabled, or open a brief issue asking the maintainer (`@katirroy37`) for a private contact channel without disclosing sensitive details.
3. Include the affected file path, Godot version, platform (Android / Windows / Linux / Web), and minimal steps to reproduce.

We aim to acknowledge reports within 5 business days and coordinate a fix before public disclosure.

## Privacy & Permissions Note

- **3D Life City** is an offline single-player open-world game.
- The Android build requests **zero dangerous permissions** (no internet, camera, microphone, contacts, or location access — verified in `export_presets.cfg`).
- Save files and settings are stored strictly inside Godot's app-scoped `user://` directory.
