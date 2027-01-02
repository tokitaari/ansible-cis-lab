# 6.05 - Tailoring: ein eigenes Profil mit dokumentierten Abweichungen

*[English](README.md)*

| Stufe | Schwierigkeit | Zeit | CIS-Bezug | Hosts |
|---|---|---|---|---|
| Stufe 6 - Über den Benchmark hinaus | ★★★★☆ | ~75 Min. | - (-) | `debian:ubuntu:fedora` |

**Konzepte:** `ComplianceAsCode`, `XCCDF tailoring`, `documented deviations`, `refine-value`, `generated remediation`

## Ziel

Mach aus dem CIS-Profil Level 1 das Profil deiner Organisation: eine Regel weniger, eine Regel mehr, ein Wert strenger, jeweils mit Begründung in der Datei, die der Scanner liest. Lass dann OpenSCAP ein Playbook für die nicht bestandenen Regeln schreiben, und prüfe es, statt es auszuführen.

## Hintergrund

Keine Organisation folgt einem Benchmark bis ins Letzte. In 4.02 hast du Ausnahmen als Datensätze
mit Begründung geführt; ein Scanner braucht dieselbe Information in seinem eigenen Format. Eine
*Tailoring-Datei* ist eine kleine XML-Datei neben dem Data Stream: ein neues Profil, das ein
vorhandenes erweitert. Die Inhalte bleiben, wie sie geliefert wurden. Lektion L22 erklärt Tailoring,
woher die Regeln kommen, und generierte Playbooks; lies sie zuerst.

Das sind die drei Abweichungen:

| | Name | Im Basisprofil | In deinem |
|---|---|---|---|
| D1 | Regel `use_pam_wheel_group_for_su` | ausgewählt | nicht ausgewählt: Administratoren nutzen `sudo` |
| D2 | Regel `no_nologin_in_shells` | nicht ausgewählt | ausgewählt: `/etc/shells` darf `nologin` nicht aufführen |
| D3 | Wert `var_accounts_user_umask` | `027` | `077`: gemeinsam genutzte Administrationshosts |

In den Dateien heißt eine Regel `xccdf_org.ssgproject.content_rule_<name>` und ein Wert
`xccdf_org.ssgproject.content_value_<name>`. Rocky gehört nicht zu dieser Übung: Eine
Tailoring-Datei wählt Regeln aus, anwendbar machen kann sie keine.

## Anforderungen

- [ ] `/lab/work/6.05/deviations.yml` enthält die Abweichungen in der Variable `deviations`: eine Liste von Datensätzen, für eine Regel mit `rule`, `selected` und `reason`, für einen Wert mit `value`, `selector` und `reason`.
- [ ] `/lab/work/6.05/site.yml` erzeugt aus dieser Variable `/lab/work/6.05/tailoring/<host>.xml`: ein Profil mit der ID `xccdf_org.ssgproject.content_profile_lab_cis_l1`, das das CIS-Profil Level 1 Server des Hosts erweitert (Namen wie in 6.04). Jede Abweichung trägt ihre Begründung als `<remark>`, und eine weitere Abweichung gibt es nicht.
- [ ] Das Play scannt debian, ubuntu und fedora mit diesem Profil und holt `reports/<host>-results.xml` und `reports/<host>.html`, wie in 6.04.
- [ ] Eine Abweichung, die `oscap` ignoriert, lässt das Play scheitern: eine falsch geschriebene Regel und auch ein falsch geschriebener Wert.
- [ ] `/lab/work/6.05/remediation/<host>.yml` ist ein Playbook, das OpenSCAP aus den Ergebnissen erzeugt hat, mit Korrekturen nur für die nicht bestandenen Regeln. Dein Play führt es nicht aus.
- [ ] `lab check 6.05` ist erfolgreich, und ein zweiter Lauf meldet `changed=0`.

## Vorgehen

```bash
lab start 6.05            # legt /lab/work/6.05/ an
cd /lab/work/6.05
cp ../6.04/site.yml .     # dein Scan aus 6.04 ist der Ausgangspunkt: rocky und die Zusammenfassung entfernen
mkdir -p templates
vim deviations.yml templates/tailoring.xml.j2 site.yml
ansible-playbook site.yml --limit debian
ansible-playbook site.yml
less remediation/debian.yml
lab check 6.05            # Tippfehler in Regel und Wert, dein site.yml, Tailoring, Ergebnisse, Korrekturen (~2 Min.)
```

Hängst du fest? `lab hint 6.05 1` (sanft) ... `lab hint 6.05 3` (fast die Lösung).  
Bestanden? Lies `lab explain 6.05` - dort stehen Stolperfallen und Praxis-Hinweise.
Die Übung ändert keine Einstellung auf den Hosts; nichts zurückzusetzen.

## Bonus (optional)

- Lies `remediation/debian.yml` und führe nur die umask-Korrektur auf debian aus: zuerst `ansible-playbook remediation/debian.yml --limit debian -b --tags accounts_umask_etc_profile --check --diff`, dann ohne `--check`. Scanne erneut: Ist die Regel jetzt `pass`?
- Warum ist `--limit` in diesem Befehl keine Option? Sieh dir die Zeile `hosts:` des generierten Playbooks an.
- Schreib dasselbe Profil mit `autotailor` und vergleiche die beiden Dateien. Was fehlt in der generierten?
- Bau das Profil in die Inhalte selbst ein, wie L22 es zeigt, und scanne mit deinem eigenen Data Stream ohne Tailoring-Datei. Welchen der beiden Wege würdest du einem anderen Team geben?
