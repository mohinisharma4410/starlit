"""Build assets/data/cities.json for birth-place and current-city search.

    pip install geonamescache
    python tools/data/build_cities.py

Data: GeoNames (https://www.geonames.org, CC BY 4.0) via the geonamescache
package (MIT). Attribution is shown in the app's About/Licences screen.

Contents
  * India: every place with population >= 5,000 (birth places are often small towns)
  * Rest of world: cities with population >= 100,000 (NRIs born abroad)
Format (compact): {"source": ..., "cities": [[name, region, countryCode, lat, lon, tz, population, aliases?], ...]}
sorted by population, so search results list bigger places first.
"""
from __future__ import annotations

import json
import os
import unicodedata
from pathlib import Path

import geonamescache

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "assets" / "data" / "cities.json"

# GeoNames admin1 codes for India -> state / UT. Each code was confirmed from
# its largest cities in the dataset (e.g. 19 -> Bengaluru, Hubballi, Mysuru).
IN_STATES = {
    "01": "Andaman and Nicobar Islands", "02": "Andhra Pradesh", "03": "Assam",
    "05": "Chandigarh", "07": "Delhi", "09": "Gujarat", "10": "Haryana",
    "11": "Himachal Pradesh", "12": "Jammu and Kashmir", "13": "Kerala",
    "14": "Lakshadweep", "16": "Maharashtra", "17": "Manipur", "18": "Meghalaya",
    "19": "Karnataka", "20": "Nagaland", "21": "Odisha", "22": "Puducherry",
    "23": "Punjab", "24": "Rajasthan", "25": "Tamil Nadu", "26": "Tripura",
    "28": "West Bengal", "29": "Sikkim", "30": "Arunachal Pradesh", "31": "Mizoram",
    "33": "Goa", "34": "Bihar", "35": "Madhya Pradesh", "36": "Uttar Pradesh",
    "37": "Chhattisgarh", "38": "Jharkhand", "39": "Uttarakhand", "40": "Telangana",
    "41": "Ladakh", "52": "Dadra and Nagar Haveli and Daman and Diu",
}


# Old / common names people still type. Matched like the main name.
ALIASES = {
    "Bengaluru": ["Bangalore"], "Mumbai": ["Bombay"], "Chennai": ["Madras"], "Kolkata": ["Calcutta"],
    "Gurugram": ["Gurgaon"], "Pune": ["Poona"], "Mysuru": ["Mysore"], "Thiruvananthapuram": ["Trivandrum"],
    "Vadodara": ["Baroda"], "Kochi": ["Cochin"], "Varanasi": ["Benares", "Banaras", "Kashi"],
    "Prayagraj": ["Allahabad"], "Hubballi": ["Hubli"], "Mangaluru": ["Mangalore"], "Belagavi": ["Belgaum"],
    "Puducherry": ["Pondicherry"], "Shimla": ["Simla"], "Kozhikode": ["Calicut"], "Thrissur": ["Trichur"],
    "Vijayawada": ["Bezawada"], "Visakhapatnam": ["Vizag"], "Kalaburagi": ["Gulbarga"],
    "Tiruchirappalli": ["Trichy"], "Thoothukudi": ["Tuticorin"], "Kanpur": ["Cawnpore"],
    "Panaji": ["Panjim"], "Ayodhya": ["Faizabad"],
}


def ascii_fold(s: str) -> str:
    return "".join(c for c in unicodedata.normalize("NFKD", s) if not unicodedata.combining(c))


def load(file_name: str) -> dict:
    data_dir = Path(os.path.dirname(geonamescache.__file__)) / "data"
    return json.loads((data_dir / file_name).read_text(encoding="utf-8"))


def main() -> None:
    countries = {c["iso"]: c["name"] for c in geonamescache.GeonamesCache().get_countries().values()}
    rows = []
    for c in load("cities5000.json").values():
        if c["countrycode"] == "IN":
            rows.append([ascii_fold(c["name"]), IN_STATES.get(c["admin1code"], "India"), "IN",
                         # A few Indian border towns are tagged Asia/Karachi in GeoNames; all of India is IST.
                         round(c["latitude"], 4), round(c["longitude"], 4), "Asia/Kolkata", c["population"]])
    for c in load("cities15000.json").values():
        if c["countrycode"] != "IN" and c["population"] >= 100_000:
            rows.append([ascii_fold(c["name"]), countries.get(c["countrycode"], c["countrycode"]),
                         c["countrycode"], round(c["latitude"], 4), round(c["longitude"], 4),
                         c["timezone"], c["population"]])
    for r in rows:
        if r[2] == "IN" and r[0] in ALIASES:
            r.append(ALIASES[r[0]])
    rows.sort(key=lambda r: -r[6])
    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_text(json.dumps({
        "source": "GeoNames (geonames.org), CC BY 4.0, via geonamescache",
        "cities": rows,
    }, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
    india = sum(1 for r in rows if r[2] == "IN")
    unmapped = sum(1 for r in rows if r[2] == "IN" and r[1] == "India")
    print(f"{len(rows)} places ({india} in India, {unmapped} without a state) -> "
          f"{OUT.relative_to(ROOT)} ({OUT.stat().st_size / 1e6:.2f} MB)")


if __name__ == "__main__":
    main()
