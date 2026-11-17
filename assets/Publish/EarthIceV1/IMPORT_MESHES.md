# Importar as 7 malhas da Terra (EarthRocks.glb)

Malhas não têm id em `Config/VfxAssets`: o jogo as procura por nome em `ReplicatedStorage.Assets.Vfx.Earth`
(`Library.mesh`, só filhos diretos). Sem elas, o Terra desenha silhuetas lisas e avisa `VFX_EARTH_NOT_READY`.

1. Studio (place de teste) → Avatar → **Import 3D** → `assets/Publish/EarthIceV1/EarthRocks.glb`.
   Importar as malhas separadas (se houver opção de juntá-las numa só, deixá-la desligada).
2. No Explorer, criar (se não existirem) as pastas `ReplicatedStorage` → `Assets` (Folder) → `Vfx` (Folder) → `Earth` (Folder).
3. Mover as 7 **MeshParts** para dentro de `Earth`, como filhos diretos, com estes nomes exatos
   (renomear se o importador acrescentou sufixo). Apagar o Model vazio que o importador criar.

```
ReplicatedStorage
└── Assets            (Folder)
    └── Vfx           (Folder)
        └── Earth     (Folder)
            ├── RockChunk1   (MeshPart)  projectile A, rubble, the biggest fragments
            ├── RockChunk2   (MeshPart)  rubble and fragments
            ├── RockChunk3   (MeshPart)  rubble and small fragments (flatter)
            ├── RockSpike1   (MeshPart)  eruption spike, straight
            ├── RockSpike2   (MeshPart)  eruption spike, leaning
            ├── RockPillar   (MeshPart)  eruption pillar, broken top
            └── RockSlab     (MeshPart)  lifted ground plate
```

4. Não mexer em tamanho, cor nem textura: o jogo copia cada MeshPart e define `Size` e `TextureID` (`EarthRock`).
5. Salvar o place. **O Rojo não apaga essas malhas**: o `default.project.json` só gerencia
   `ReplicatedStorage.Shared` e `ReplicatedStorage.Remotes`; `ReplicatedStorage.Assets` não está no projeto e é
   preservado na sincronização (como `Assets.Vfx.Fireball` e `Assets.Animations`). Nunca colocar `Assets` no projeto.
6. Conferir com `tools/vfx/ReportVfxAssets.lua` na Command Bar: linha `PRESENT meshes Earth` com os 7 nomes.
