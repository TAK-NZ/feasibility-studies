"""Read the sample's transport stream and decode the MISB 0601 packets in it."""
import datetime

KEY = bytes.fromhex('060e2b34020b01010e01030101000000')
KLV_PID = 497

# tag: (name, signed, low, high)
TAGS = {
    5: ('heading', False, 0, 360), 6: ('pitch', True, -20, 20), 7: ('roll', True, -50, 50),
    13: ('lat', True, -90, 90), 14: ('lon', True, -180, 180), 15: ('alt', False, -900, 19000),
    16: ('hfov', False, 0, 180), 17: ('vfov', False, 0, 180), 18: ('rel_az', False, 0, 360),
    19: ('rel_el', True, -180, 180), 20: ('rel_roll', False, 0, 360), 21: ('slant', False, 0, 5000000),
    23: ('fc_lat', True, -90, 90), 24: ('fc_lon', True, -180, 180), 25: ('fc_elev', False, -900, 19000),
}

def ber(data, i):
    n = data[i]
    if n < 0x80:
        return n, i + 1
    size = n & 0x7f
    return int.from_bytes(data[i + 1:i + 1 + size], 'big'), i + 1 + size

def decode(packet):
    length, i = ber(packet, len(KEY))
    end, out = i + length, {}
    while i < end:
        tag = packet[i]
        size, i = ber(packet, i + 1)
        raw = packet[i:i + size]
        i += size
        if tag == 2:
            out['utc'] = datetime.datetime.fromtimestamp(int.from_bytes(raw, 'big') / 1e6, datetime.timezone.utc)
        elif tag in TAGS:
            name, signed, low, high = TAGS[tag]
            value, bits = int.from_bytes(raw, 'big', signed=signed), 8 * size
            if signed:
                out[name] = value * (high - low) / (2 ** bits - 2)
            else:
                out[name] = low + value * (high - low) / (2 ** bits - 1)
    return out

def packets(path, pid=KLV_PID):
    """Every complete packet, with the number of the payload that carried it."""
    data = open(path, 'rb').read()
    pes, found = [], None
    for offset in range(0, len(data) - 187, 188):
        p = data[offset:offset + 188]
        if ((p[1] & 0x1f) << 8 | p[2]) != pid:
            continue
        start = 4 + (1 + p[4] if p[3] & 0x20 else 0)
        if p[1] & 0x40:
            pes.append(bytearray())
        if pes:
            pes[-1] += p[start:]
    out = []
    for number, payload in enumerate(pes):
        at = payload.find(KEY)
        if at >= 0:
            out.append((number, decode(bytes(payload[at:]))))
    return out, len(pes)
