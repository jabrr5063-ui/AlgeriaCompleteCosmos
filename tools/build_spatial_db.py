import os
import struct
import math
import osmium

CHUNK_SIZE_DEG = 0.01
MAGIC_HEADER = b"DZCOSMOS"
VERSION = 1

TYPE_ROAD = 1
TYPE_BUILDING = 2
TYPE_POI = 3

class AlgeriaOSMHandler(osmium.SimpleHandler):
    def __init__(self):
        super().__init__()
        self.chunks = {}
        self.stats = {"roads": 0, "buildings": 0, "pois": 0}

    def _get_grid_key(self, lat: float, lon: float):
        return (int(math.floor(lon / CHUNK_SIZE_DEG)), int(math.floor(lat / CHUNK_SIZE_DEG)))

    def _add_record(self, gx: int, gy: int, payload: bytes):
        key = (gx, gy)
        if key not in self.chunks:
            self.chunks[key] = bytearray()
        self.chunks[key].extend(payload)

    def node(self, n):
        if not n.location.valid():
            return
        amenity = n.tags.get("amenity", "")
        shop = n.tags.get("shop", "")
        if amenity in ("fuel", "cafe", "restaurant", "mosque", "hospital") or shop:
            lat, lon = n.location.lat, n.location.lon
            gx, gy = self._get_grid_key(lat, lon)
            name = (n.tags.get("name:ar") or n.tags.get("name") or "").encode("utf-8")[:100]
            tag_str = f"{amenity or shop}|".encode("utf-8") + name
            rec = struct.pack("<BffB", TYPE_POI, lat, lon, len(tag_str)) + tag_str
            self._add_record(gx, gy, rec)
            self.stats["pois"] += 1

    def way(self, w):
        highway = w.tags.get("highway")
        building = w.tags.get("building")
        if not highway and not building:
            return

        coords = []
        for nd in w.nodes:
            if nd.location.valid():
                coords.append((nd.location.lat, nd.location.lon))
        if len(coords) < 2:
            return

        gx, gy = self._get_grid_key(coords[0][0], coords[0][1])

        if highway:
            road_class = 2 if highway in ("motorway", "trunk", "primary") else 1
            pts_packed = b"".join(struct.pack("<ff", lat, lon) for lat, lon in coords[:48])
            rec = struct.pack("<BBH", TYPE_ROAD, road_class, len(coords[:48])) + pts_packed
            self._add_record(gx, gy, rec)
            self.stats["roads"] += 1
        elif building:
            try:
                levels = max(1, min(25, int(w.tags.get("building:levels", "2"))))
            except ValueError:
                levels = 2
            name = (w.tags.get("name:ar") or w.tags.get("name") or "").encode("utf-8")[:64]
            pts_packed = b"".join(struct.pack("<ff", lat, lon) for lat, lon in coords[:24])
            rec = struct.pack("<BBHB", TYPE_BUILDING, levels, len(coords[:24]), len(name)) + name + pts_packed
            self._add_record(gx, gy, rec)
            self.stats["buildings"] += 1

def main():
    os.makedirs("data", exist_ok=True)
    pbf = "data/algeria-latest.osm.pbf"
    out = "data/algeria_national_tiles.bin"
    print("Compiling all 58 wilayas of Algeria...")
    handler = AlgeriaOSMHandler()
    handler.apply_file(pbf, locations=True, idx="sparse_mem_array")

    keys = sorted(handler.chunks.keys())
    offset = 16 + (len(keys) * 20)
    idx_buf = bytearray()
    for gx, gy in keys:
        sz = len(handler.chunks[(gx, gy)])
        idx_buf.extend(struct.pack("<iiQI", gx, gy, offset, sz))
        offset += sz

    with open(out, "wb") as f:
        f.write(struct.pack("<8sII", MAGIC_HEADER, VERSION, len(keys)))
        f.write(idx_buf)
        for gx, gy in keys:
            f.write(handler.chunks[(gx, gy)])

    size_mb = os.path.getsize(out) / (1024 * 1024)
    print(f"Done! Chunks: {len(keys)} | Stats: {handler.stats} | Size: {size_mb:.2f} MB")

if __name__ == "__main__":
    main()
