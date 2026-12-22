#!/usr/bin/env python3
"""Write the German law expectations. See ../README.md. Edit the tables here, not the JSON files."""

import datetime
import json
import pathlib

FIRST, LAST = 2017, 2035

# Easter Sundays as a literal list, so this check shares no algorithm with the engines.
EASTER = {
    2017: (4, 16), 2018: (4, 1), 2019: (4, 21), 2020: (4, 12), 2021: (4, 4), 2022: (4, 17),
    2023: (4, 9), 2024: (3, 31), 2025: (4, 20), 2026: (4, 5), 2027: (3, 28), 2028: (4, 16),
    2029: (4, 1), 2030: (4, 21), 2031: (4, 13), 2032: (3, 28), 2033: (4, 17), 2034: (4, 9),
    2035: (3, 25),
}


def fixed(month, day):
    return lambda year: datetime.date(year, month, day)


def easter(offset):
    return lambda year: datetime.date(year, *EASTER[year]) + datetime.timedelta(days=offset)


def repentance_day(year):
    """The Wednesday before November 23."""
    return next(day for day in (datetime.date(year, 11, d) for d in range(16, 23))
                if day.weekday() == 2)


DAYS = {
    "Neujahr": fixed(1, 1),
    "Heilige Drei Könige": fixed(1, 6),
    "Internationaler Frauentag": fixed(3, 8),
    "Karfreitag": easter(-2),
    "Ostersonntag": easter(0),
    "Ostermontag": easter(1),
    "Tag der Arbeit": fixed(5, 1),
    "Tag der Befreiung": fixed(5, 8),
    "Christi Himmelfahrt": easter(39),
    "Pfingstsonntag": easter(49),
    "Pfingstmontag": easter(50),
    "Fronleichnam": easter(60),
    "Jahrestag des Volksaufstands 1953": fixed(6, 17),
    "Augsburger Friedensfest": fixed(8, 8),
    "Mariä Himmelfahrt": fixed(8, 15),
    "Weltkindertag": fixed(9, 20),
    "Tag der Deutschen Einheit": fixed(10, 3),
    "Reformationstag": fixed(10, 31),
    "Allerheiligen": fixed(11, 1),
    "Buß- und Bettag": repentance_day,
    "1. Weihnachtstag": fixed(12, 25),
    "2. Weihnachtstag": fixed(12, 26),
}

NATIONWIDE = ["Neujahr", "Karfreitag", "Ostermontag", "Tag der Arbeit", "Christi Himmelfahrt",
              "Pfingstmontag", "Tag der Deutschen Einheit", "1. Weihnachtstag",
              "2. Weihnachtstag"]

# Profile -> [(holiday, first year, last year)] on top of NATIONWIDE; None = open.
ALWAYS = (None, None)
EXTRA = {
    "DE-BB": [("Ostersonntag", *ALWAYS), ("Pfingstsonntag", *ALWAYS), ("Reformationstag", *ALWAYS)],
    "DE-BE": [("Internationaler Frauentag", 2019, None), ("Tag der Befreiung", 2020, 2020),
              ("Tag der Befreiung", 2025, 2025),
              ("Jahrestag des Volksaufstands 1953", 2028, 2028)],
    "DE-BW": [("Heilige Drei Könige", *ALWAYS), ("Fronleichnam", *ALWAYS),
              ("Allerheiligen", *ALWAYS)],
    "DE-BY": [("Heilige Drei Könige", *ALWAYS), ("Fronleichnam", *ALWAYS),
              ("Allerheiligen", *ALWAYS)],
    "DE-HB": [("Reformationstag", 2018, None)],
    "DE-HE": [("Fronleichnam", *ALWAYS)],
    "DE-HH": [("Reformationstag", 2018, None)],
    "DE-MV": [("Internationaler Frauentag", 2023, None), ("Reformationstag", *ALWAYS)],
    "DE-NI": [("Reformationstag", 2018, None)],
    "DE-NW": [("Fronleichnam", *ALWAYS), ("Allerheiligen", *ALWAYS)],
    "DE-RP": [("Fronleichnam", *ALWAYS), ("Allerheiligen", *ALWAYS)],
    "DE-SH": [("Reformationstag", 2018, None)],
    "DE-SL": [("Fronleichnam", *ALWAYS), ("Mariä Himmelfahrt", *ALWAYS),
              ("Allerheiligen", *ALWAYS)],
    "DE-SN": [("Reformationstag", *ALWAYS), ("Buß- und Bettag", *ALWAYS)],
    "DE-ST": [("Heilige Drei Könige", *ALWAYS), ("Reformationstag", *ALWAYS)],
    "DE-TH": [("Weltkindertag", 2019, None), ("Reformationstag", *ALWAYS)],
}
EXTRA["DE-BY-EVANG"] = EXTRA["DE-BY"]
EXTRA["DE-BY-KATH"] = EXTRA["DE-BY"] + [("Mariä Himmelfahrt", *ALWAYS)]
EXTRA["DE-BY-A"] = EXTRA["DE-BY-KATH"] + [("Augsburger Friedensfest", *ALWAYS)]
EXTRA["DE-SN-BZ"] = EXTRA["DE-SN"] + [("Fronleichnam", *ALWAYS)]
for district in ("EIC", "UH", "WAK"):
    EXTRA[f"DE-TH-{district}"] = EXTRA["DE-TH"] + [("Fronleichnam", *ALWAYS)]

BY_LAW = ("BayFTG Art. 1", "https://www.gesetze-bayern.de/Content/Document/BayFTG/True", "law")
TH_LAW = ("ThürFtG § 2 (as amended March 26, 2019), § 10 Abs. 1",
          "https://www.kirchenrecht-ekm.de/pdf/9627.pdf", "law")
SN_LAW = ("SächsSFG § 1 Abs. 1", "https://recht.sachsen.de/vorschrift_gesamt/3997/48096.pdf", "law")
SOURCES = {
    "DE-BB": [("FTG Brandenburg § 2 Abs. 1", "https://bravors.brandenburg.de/gesetze/ftg_2015",
               "law")],
    "DE-BE": [("Gesetz über die Sonn- und Feiertage § 1 (bill Drs. 18/1522: March 8, May 8, 2020)",
               "https://www.parlament-berlin.de/ados/18/IIIPlen//vorgang/d18-1522.pdf", "law"),
              ("Viertes Änderungsgesetz of July 10, 2024 (May 8, 2025 and June 17, 2028)",
               "https://pardok.parlament-berlin.de/starweb/adis/citat/VT/19/gvbl/g24280460.pdf",
               "law")],
    "DE-BW": [("FTG Baden-Württemberg § 1", "https://kirchenrecht-ekwue.de/pdf/17174.pdf", "law")],
    "DE-BY": [BY_LAW], "DE-BY-EVANG": [BY_LAW], "DE-BY-KATH": [BY_LAW], "DE-BY-A": [BY_LAW],
    "DE-HB": [("Gesetz über die Sonn- und Feiertage § 2 (amended June 26, 2018)",
               "https://www.gesetzblatt.bremen.de/fastmedia/218/2018_06_28_GBl_Nr_0063_signed.pdf",
               "law")],
    "DE-HE": [("HFeiertagsG § 1 Abs. 1", "https://www.kirchenrecht-ekhn.de/document/19572", "law")],
    "DE-HH": [("Feiertagsgesetz § 1 (amended March 12, 2018, HmbGVBl. S. 63)",
               "https://www.weka.de/ordnungsamt-gewerbeamt/feiertagsgesetz-hamburg/", "secondary")],
    "DE-MV": [("FTG M-V § 2 Abs. 1 (amended July 2022: March 8)",
               "https://www.dokumentation.landtag-mv.de/parldok/dokument/53736/"
               "gesetz_und_verordnungsblatt_2022_31.pdf", "law")],
    "DE-NI": [("NFeiertagsG § 2 (amended June 22, 2018)",
               "https://www.ms.niedersachsen.de/download/144054/Schriftlicher_Bericht.pdf", "law")],
    "DE-NW": [("Feiertagsgesetz NW § 2 Abs. 1", "https://lexmea.de/gesetz/feiertg-nrw/2", "law")],
    "DE-RP": [("LFtG Rheinland-Pfalz § 2",
               "https://www.feiertage-deutschland.de/bundesland/rheinland-pfalz/", "secondary")],
    "DE-SH": [("SFTG § 2", "https://gesetze.co/SH/SFTG/2", "law")],
    "DE-SL": [("SFG Saarland § 2 Abs. 1", "https://sadaba.de/GSLT_SFG.html", "law")],
    "DE-SN": [SN_LAW],
    "DE-SN-BZ": [SN_LAW, ("FronleichnamsVO, Anlage zu § 1",
                          "https://www.revosax.sachsen.de/vorschrift/4142-FronleichnamsVO", "law")],
    "DE-ST": [("FeiertG LSA § 2", "https://www.kirchenrecht-ekm.de/pdf/9628.pdf", "law")],
    "DE-TH": [TH_LAW],
}
for district in ("EIC", "UH", "WAK"):
    SOURCES[f"DE-TH-{district}"] = [
        TH_LAW, ("Municipalities observing Corpus Christi (DGB overview)",
                 "https://www.dgb.de/service/ratgeber/feiertage/", "secondary")]
REFORMATION_2017 = ("October 31, 2017 as a one-time holiday in every state (bpb)",
                    "https://www.bpb.de/politik/hintergrund-aktuell/258574/reformationsjubilaeum",
                    "secondary")


def holidays(profile, year):
    names = set(NATIONWIDE)
    names.update(name for name, first, last in EXTRA[profile]
                 if (first is None or first <= year) and (last is None or year <= last))
    if year == 2017:
        names.add("Reformationstag")
    return sorted([DAYS[name](year).isoformat(), name] for name in names)


def main():
    for profile in EXTRA:
        sources = SOURCES[profile] + [REFORMATION_2017]
        lines = ["{", f'  "profile": {json.dumps(profile)},', '  "sources": [']
        lines.append(",\n".join(
            "    " + json.dumps({"law": law, "url": url, "kind": kind}, ensure_ascii=False)
            for law, url, kind in sources))
        lines += ["  ],", '  "years": {']
        lines.append(",\n".join(
            f'    "{year}": ' + json.dumps(holidays(profile, year), ensure_ascii=False)
            for year in range(FIRST, LAST + 1)))
        lines += ["  }", "}"]
        path = pathlib.Path(__file__).with_name(f"{profile}.json")
        path.write_text("\n".join(lines) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
