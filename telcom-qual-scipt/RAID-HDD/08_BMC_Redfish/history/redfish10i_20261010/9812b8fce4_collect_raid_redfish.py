"""Collect RAID Redfish evidence with GET only and explicit field provenance."""
import argparse
import base64
import csv
import datetime
import json
import os
from pathlib import Path
import re
import ssl
import urllib.error
import urllib.request

FIELDS = ['Manufacturer', 'SerialNumber', 'Model', 'FirmwareVersion',
          'RAIDName', 'ControllerName', 'Size', 'BBUModel', 'BBUHealth', 'Health']

def walk(value, path='$'):
    if isinstance(value, dict):
        for key, child in value.items():
            yield path + '.' + key, key, child
            yield from walk(child, path + '.' + key)
    elif isinstance(value, list):
        for i, child in enumerate(value):
            yield from walk(child, path + f'[{i}]')

def populated(value):
    return value is not None and value != '' and value not in ['N/A', 'Unknown']

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--host', required=True)
    parser.add_argument('--expected-serial', required=True)
    parser.add_argument('--output', required=True)
    parser.add_argument('--replay', help='Replay captured responses locally without network requests')
    args = parser.parse_args()
    out = Path(args.output)
    out.mkdir(parents=True, exist_ok=False)
    token = '' if args.replay else base64.b64encode((os.environ['REDFISH_USER'] + ':' + os.environ['REDFISH_PASSWORD']).encode()).decode()
    context = ssl._create_unverified_context()
    index, documents = [], {}
    replay_root = Path(args.replay) if args.replay else None
    replay_index = {r['uri']: r for r in json.loads((replay_root / 'index.json').read_text(encoding='utf-8'))} if replay_root else {}

    def get(uri):
        if not uri.startswith('/redfish/v1/') or '..' in uri or '\\' in uri:
            raise ValueError('Unexpected URI')
        if uri in documents:
            return documents[uri]
        filename = f'{len(index):03d}_' + re.sub(r'[^a-zA-Z0-9_.-]', '_', uri.strip('/')) + '.json'
        row = {'uri': uri, 'file': filename, 'time': datetime.datetime.now(datetime.timezone.utc).isoformat(), 'method': 'GET'}
        if replay_root:
            captured = replay_index.get(uri)
            if not captured:
                row['error'] = 'Resource was not captured'
                index.append(row)
                return None
            row.update(captured)
            index.append(row)
            if captured.get('http') != 200:
                return None
            raw_path = replay_root / captured['file']
            if not raw_path.exists():
                raw_path = replay_root / 'raw' / captured['file']
            raw = raw_path.read_bytes()
            (out / captured['file']).write_bytes(raw)
            documents[uri] = json.loads(raw)
            return documents[uri]
        request = urllib.request.Request('https://' + args.host + uri,
                                       headers={'Authorization': 'Basic ' + token, 'Accept': 'application/json'}, method='GET')
        try:
            with urllib.request.urlopen(request, context=context, timeout=12) as response:
                raw = response.read()
                row['http'] = response.status
            (out / filename).write_bytes(raw)
            data = json.loads(raw)
            documents[uri] = data
            row['valid_json'] = True
            index.append(row)
            return data
        except urllib.error.HTTPError as exc:
            row['http'] = exc.code
            (out / filename).write_bytes(exc.read())
        except Exception as exc:
            row['error'] = type(exc).__name__ + ': ' + str(exc)
        index.append(row)
        return None

    system_uri = '/redfish/v1/Systems/1'
    system = get(system_uri)
    if not system or system.get('SerialNumber') != args.expected_serial:
        (out / 'index.json').write_text(json.dumps(index, indent=2), encoding='utf-8')
        raise SystemExit('Target identity unavailable or mismatched; collection stopped.')
    inventory_uri = system_uri + '/Oem/Chinatelecom/Inventory/RAID'
    inventory = get(inventory_uri)
    storage_uri = system.get('Storage', {}).get('@odata.id', system_uri + '/Storages')
    queue = [storage_uri]
    seen = set()
    while queue and len(seen) < 50:
        uri = queue.pop(0)
        if uri in seen:
            continue
        seen.add(uri)
        data = get(uri)
        if not data:
            continue
        for path, key, value in walk(data):
            if key == '@odata.id' and isinstance(value, str) and '#' not in value:
                # Follow storage, controller, volume, and battery resources only.
                if value.startswith(storage_uri + '/') and '/Actions/' not in value and '/Drives/' not in value:
                    if value not in seen:
                        queue.append(value)
        nxt = data.get('Members@odata.nextLink') or data.get('@odata.nextLink')
        if nxt and nxt not in seen:
            queue.append(nxt)

    info = inventory.get('Information', []) if isinstance(inventory, dict) else []
    results = []
    matched = 0
    for number, card in enumerate(info):
        if not isinstance(card, dict):
            continue
        if '10i' not in str(card.get('Type', '')).lower():
            continue
        matched += 1
        card_name = card.get('CardName', str(number))
        card_uri = storage_uri + '/' + card_name
        scopes = [(inventory_uri, f'$.Information[{number}]', card)]
        for uri, doc in documents.items():
            if uri == card_uri or uri.startswith(card_uri + '/'):
                scopes.append((uri, '$', doc))
        for field in FIELDS:
            direct, alternatives = [], []
            for uri, prefix, doc in scopes:
                for path, key, value in walk(doc, prefix):
                    if key == field and populated(value):
                        if field == 'Health' and ('/Volumes/' in uri or any(x in path for x in ['Capacitance', 'Battery', '.Volumes'])):
                            continue
                        direct.append({'uri': uri, 'path': path, 'value': value})
                    alias = (
                        field == 'RAIDName' and key == 'Name' and '/Volumes/' in uri
                        or field == 'ControllerName' and key == 'Name' and 'StorageControllers[' in path
                        or field == 'Size' and key == 'CapacityBytes' and '/Volumes/' in uri
                        or field == 'BBUModel' and key in ['CapacitanceName', 'BatteryModel']
                        or field == 'BBUHealth' and key == 'Health' and any(x in path for x in ['CapacitanceStatus', 'BatteryStatus'])
                    )
                    if alias and populated(value):
                        alternatives.append({'uri': uri, 'path': path, 'value': value})
            failed = [r for r in index if (r['uri'] == inventory_uri or r['uri'].startswith(card_uri)) and r.get('http') != 200]
            status = 'PASS' if direct or (alternatives and field in ['RAIDName', 'ControllerName', 'Size']) else ('PENDING_MAPPING' if alternatives else ('PENDING_CAPTURE' if failed else 'FAIL_MISSING'))
            reason = ''
            controller_doc = documents.get(card_uri, {})
            capacitance_states = [value for path, key, value in walk(controller_doc)
                                  if key == 'State' and 'CapacitanceStatus' in path]
            volume_doc = documents.get(card_uri + '/Volumes')
            if not direct and field in ['BBUModel', 'BBUHealth'] and 'Absent' in capacitance_states:
                status = 'PENDING_HARDWARE_ABSENT'
                reason = 'BMC reports CapacitanceStatus.State=Absent; model/health support cannot be verified with this hardware state.'
                alternatives = [{'uri': card_uri, 'path': path, 'value': value}
                                for path, key, value in walk(controller_doc)
                                if key in ['CapacitanceName', 'CapacitanceStatus']]
            if not direct and field in ['RAIDName', 'Size'] and isinstance(volume_doc, dict) and volume_doc.get('Members') == []:
                status = 'NOT_APPLICABLE_NO_VOLUME'
                reason = 'This controller has no logical volumes in the captured collection; the data controller is evaluated separately.'
            # A successful GET verifies field availability, not physical accuracy.
            results.append({'controller': card_name, 'field': field, 'status': status,
                            'direct': direct, 'alternatives': alternatives, 'reason': reason})
    if not matched:
        results = [{'controller': 'UNAVAILABLE', 'field': field, 'status': 'PENDING_CAPTURE',
                    'direct': [], 'alternatives': [],
                    'reason': 'No 10i controller available in the captured RAID inventory; no field support verdict can be made.'}
                   for field in FIELDS]
    summary = {'observed_at_utc': datetime.datetime.now(datetime.timezone.utc).isoformat(),
               'mode': 'offline_replay' if replay_root else 'live_get',
               'identity_match': True, 'power_state': system.get('PowerState'),
               'matched_10i_cards': matched, 'requests': len(index), 'queue_truncated': bool(queue),
               'http_failures': [r for r in index if r.get('http') != 200],
               'criterion': 'PASS requires a populated requested field or its standard semantic equivalent: volume Name, controller Name, or volume CapacityBytes. Absent capacitance hardware remains pending. Physical accuracy is not established by GET alone.',
               'results': results}
    counts = {}
    for row in results:
        counts[row['status']] = counts.get(row['status'], 0) + 1
    summary['counts'] = counts
    summary['overall'] = 'PENDING' if not matched or queue or any(k.startswith('PENDING') for k in counts) else ('FAIL' if 'FAIL_MISSING' in counts else 'PASS')
    (out / 'index.json').write_text(json.dumps(index, ensure_ascii=False, indent=2), encoding='utf-8')
    (out / 'results.json').write_text(json.dumps(summary, ensure_ascii=False, indent=2), encoding='utf-8')
    with (out / 'field_results.csv').open('w', encoding='utf-8-sig', newline='') as stream:
        writer = csv.writer(stream)
        writer.writerow(['Controller', 'Field', 'Status', 'Evidence'])
        for row in results:
            writer.writerow([row['controller'], row['field'], row['status'], json.dumps(row['direct'] or row['alternatives'], ensure_ascii=False)])
    print(json.dumps({k: summary[k] for k in ['identity_match', 'power_state', 'matched_10i_cards', 'requests', 'counts', 'overall']}, ensure_ascii=False))
    print('Evidence: ' + str(out))

if __name__ == '__main__':
    main()
