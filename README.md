<p align="center">
  <img src="assets/logo.jpg" width="128" height="128" alt="Yoru ikona">
</p>

<h1 align="center">Yoru</h1>

<p align="center">
  Osobna anime aplikacija za iPhone — crna, narančasta, brza.<br>
  <sub>夜 (yoru) = noć</sub>
</p>

---

## Što je Yoru

Yoru je moja osobna iOS aplikacija za gledanje animea, napravljena na
temelju [AniBee](https://github.com/sezkc16/anibee) aplikacije (autor
Toji) i potpuno redizajnirana. Podaci o animeima dolaze s
[AniList](https://anilist.co), a epizode se puštaju online ili preko
torrenta.

Nije za distribuciju — gradim je za sebe i instaliram preko Feathera /
ESigna.

## Mogućnosti

**Početna**
- Velik banner s animeima u trendu i gumbom **GLEDAJ**
- Nastavi gledati, Moja lista, **Top 10 danas** s velikim brojevima
- **Danas izlazi** — epizode koje izlaze danas, s točnim vremenom
- **Jer si gledao…** — preporuke prema onome što gledaš
- U trendu, Popularno, Najbolje ocijenjeno, Najnovije, Filmovi — uživo s AniList-a
- Ilustrirani **žanrovi**

**Pretraga**
- Sve / Serije / Filmovi, filteri Godina · Status · Format, žanrovi
- Čist popis rezultata s posterom, ocjenom i brojem epizoda

**Stranica animea**
- Velik naslov, gumb **GLEDAJ**, sezone
- Epizode kao kartice sa slikom (ili kućice s brojevima), SUB / DUB
- Kartica **Torrenti** za gledanje dok se preuzima

**Player** (libmpv)
- Velik narančasti gumb za pauzu, ±10 s, **Preskoči intro** (AniSkip)
- Titlovi, Zvuk, Kvaliteta, Server, brzina, glasnoća, timer za spavanje
- Slika u slici, Chromecast, automatski sljedeća epizoda

**Ostalo**
- Jezik: **Hrvatski** / English / Automatski
- Preuzimanje epizoda za gledanje bez interneta
- AniList i MyAnimeList sinkronizacija, TorBox / Real-Debrid
- Zaključavanje aplikacije (PIN + Face ID)
- Uvoz sigurnosnih kopija iz AniBee

## Instalacija

1. Otvori **[Releases](../../releases/latest)** i preuzmi
   `Yoru-<verzija>-unsigned.ipa`.
2. Otvori je u **Featheru** ili **ESignu**, potpiši i instaliraj.
3. Yoru se instalira pored originalnog AniBee (bundle ID
   `com.filipkos.yoru`). Podatke prebaciš preko *Export backup* u AniBee
   → *Postavke → Uvezi kopiju* u Yoruu.

## Build na Macu

Treba: Xcode, Flutter 3.47.7, Go, CocoaPods.

```bash
git checkout -- . && git pull && ./build_ipa_mac.sh
```

Rezultat: `Yoru-<verzija>-unsigned.ipa` u mapi projekta.

Objava novog izdanja na GitHub (treba `gh`: `brew install gh && gh auth login`):

```bash
./release_mac.sh
```

## Dizajn

- Pozadina potpuno crna, kartice `#141519` / `#23252B`, naglasak `#F47521`
- Font **Inter**, oštri kutovi, vlastite linijske ikone
- Upute za AI alate (Claude Code, Codex): [`CLAUDE.md`](CLAUDE.md) / [`AGENTS.md`](AGENTS.md)

## Zasluge

- Originalna aplikacija: **AniBee** — Toji ([sezkc16/anibee](https://github.com/sezkc16/anibee))
- Podaci: [AniList](https://anilist.co) · preskakanje uvoda: [AniSkip](https://aniskip.com)
- Player: [media_kit](https://github.com/media-kit/media-kit) (libmpv)
- Torrent engine: [anacrolix/torrent](https://github.com/anacrolix/torrent)
- Font: [Inter](https://rsms.me/inter/) (SIL Open Font License)
