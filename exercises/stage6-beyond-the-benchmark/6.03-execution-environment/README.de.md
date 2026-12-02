# 6.03 - Execution Environment: der Control-Node als Image

*[English](README.md)*

| Stufe | Schwierigkeit | Zeit | CIS-Bezug | Hosts |
|---|---|---|---|---|
| Stufe 6 - Über den Benchmark hinaus | ★★★★☆ | ~90 Min. | - (-) | `targets` |

**Konzepte:** `execution environment`, `ansible-builder`, `build context`, `base image`, `reproducible control node`

## Ziel

Beschreibe den Control-Node des Labs als Execution Environment - dasselbe ansible-core, dieselben Collections, dasselbe Python-Paket, auf das es ankommt -, baue ihn mit `ansible-builder` und Docker zu einem Container-Image und lass ein Playbook in diesem Image gegen die acht Targets laufen.

## Hintergrund

Jeder Lauf bisher hing davon ab, was im Control-Node installiert ist: `control/requirements.txt`
pinnt ansible, ansible-core und die Werkzeuge. Auf dem Laptop eines Kollegen, in einem CI-Job oder
auf AWX trifft dasselbe Playbook auf andere Versionen. Ein *Execution Environment* (EE) packt den
Control-Node in ein Container-Image: Wer das Image startet, startet dasselbe Ansible. Lektion L20
erklärt EEs und `ansible-builder`; lies sie zuerst.

`ansible-builder` ist im Control-Node installiert, eine Container-Runtime gibt es dort aber nicht.
Deshalb ist die Arbeit geteilt: Im Control-Node schreibst du `execution-environment.yml` und lässt
`ansible-builder create` daraus einen *Build-Kontext* machen (ein `Dockerfile` und seine Dateien);
auf dem Host baut Docker aus diesem Kontext das Image und startet es. Den Host-Teil übernimmt
`./lab.sh`:

| Befehl (auf dem Host, im Lab-Verzeichnis) | Was er tut |
|---|---|
| `./lab.sh ee build` | baut `work/6.03/context` zum Image `ansible-cis-lab/ee:latest` (Compose-Service `ee`, Profil `ee`) |
| `./lab.sh ee run <Befehl>` | führt den Befehl in einem neuen Container dieses Images aus, im Lab-Netz, mit dem SSH-Schlüssel und der `ansible.cfg` des Labs, in dem Lab-Verzeichnis, in dem du gerade bist |

`lab start 6.03` kopiert ein `site.yml`. Es liest die Targets nur (Facts) und schreibt
`ee-run.json` neben sich: die Versionen von ansible-core, Python, Betriebssystem und Collections
des Controllers, der es ausgeführt hat, und die Distribution jedes Targets. Über diesen Report
sieht der Check in das Image hinein.

## Anforderungen

- [ ] `/lab/work/6.03/execution-environment.yml` nutzt Schema-Version 3 und ein RPM-basiertes Basis-Image (Fedora, CentOS Stream, Rocky, AlmaLinux oder UBI), das Python 3.13 oder neuer mitbringt.
- [ ] Es pinnt genau die Versionen dieses Control-Nodes: `ansible-core`, die Collections `ansible.posix` und `community.general` und das Python-Paket `cryptography`. Lies sie im Control-Node ab; schreib sie nicht aus dieser README ab.
- [ ] Das Image erreicht die Targets: Alles, was Ansible für die Verbindung über SSH braucht, ist darin.
- [ ] `/lab/work/6.03/context/` wurde von `ansible-builder create` aus der aktuellen Fassung der Definition geschrieben.
- [ ] `ee-run.json` wurde von `site.yml` geschrieben, das im aus diesem Kontext gebauten Image lief, nach dem letzten `create`: ein Controller, der nicht dieser Control-Node ist, dieselben Versionen, Facts von allen acht Targets.
- [ ] `lab check 6.03` ist erfolgreich.

## Vorgehen

Im Control-Node (`./lab.sh shell`):

```bash
lab start 6.03            # legt /lab/work/6.03/ mit site.yml an
cd /lab/work/6.03
ansible --version; ansible-galaxy collection list; pip show cryptography   # die Versionen zum Pinnen
vim execution-environment.yml
ansible-builder create    # schreibt context/ - nach jeder Änderung der Definition erneut
```

Auf dem Host, im Lab-Verzeichnis (ein zweites Terminal):

```bash
./lab.sh ee build                                          # der erste Build dauert 2-3 Min.
./lab.sh ee run ansible-playbook work/6.03/site.yml
./lab.sh ee run ansible --version                          # jeder Befehl läuft im Image
```

Zurück im Control-Node: `cat ee-run.json`, dann `lab check 6.03` (~15 s).

Der erste Build lädt das Fedora-Basis-Image und die Pakete (PyPI, Galaxy); das Image belegt etwa
530 MB. Ein Galaxy-Download endet manchmal mit `Connection reset by peer`: `./lab.sh ee build`
versucht es dann erneut, bis zu dreimal. Wenn du fertig bist, gibt
`docker image rm ansible-cis-lab/ee:latest` den Platz wieder frei.

Hängst du fest? `lab hint 6.03 1` (sanft) ... `lab hint 6.03 3` (fast die Lösung).  
Bestanden? Lies `lab explain 6.03` - dort stehen Stolperfallen und Praxis-Hinweise.
Die Übung liest die Targets nur; nichts zurückzusetzen.

## Bonus (optional)

- Bring den Callback aus 6.02 ins Image: Kopiere `cis_report.py` mit `additional_build_files` in den Build-Kontext und mit einem Schritt in `additional_build_steps` nach `/usr/share/ansible/plugins/callback/`. Lass das `site.yml` von 6.02 mit aktiviertem Callback im Image laufen - so kommt ein Plugin auf AWX oder Automation Platform.
- Das Build-Log zeigt noch eine `CryptographyDeprecationWarning`, obwohl das Image die gepinnte Version hat. Finde die Stufe, die sie ausgibt, und lass sie mit einem `append_base`-Schritt verschwinden.
- Führe `ansible-builder create --output-filename Containerfile` aus und vergleiche: Warum schreibt der Control-Node des Labs ohne diese Option ein `Dockerfile`?
- Sieh dir die Schichten mit `docker history ansible-cis-lab/ee:latest` an: Welcher Schritt macht das Image groß, und was steuert das Basis-Image bei?
