# Changelog

## 0.6.2
- Fixes the game crashing when you close it after a modded rod was out. ItemForge kept its cached rod shapes and shaders until after the graphics system had shut down; it now lets go of them as the game closes. Also stops its per-frame work the moment the game starts closing.
