#!/usr/bin/env python3
"""An AI service of the tests' own: OpenAI's chat completions and images, Anthropic's
Messages. It answers by rule, not by thinking:

- a user's message "note: TEXT" -> the tool `add_note` asked with {"text": TEXT}
- "two: A, B" -> `add_note` asked twice in one answer
- "click: NAME" -> the tool `ui_click` asked with {"name": NAME}
- "tool: NAME {JSON}" -> the tool NAME asked with those arguments
- the tools' results back -> "Done: " and the results joined by " | "
- anything else -> "You said: " and the text (and "with a picture" when one came)

A model whose name starts with "reasoner" refuses tools unless asked with reasoning_effort "none"
(as OpenAI's reasoning models do through chat completions).

Anthropic's Messages asked with "stream": true answer as a stream of events (0.99.42).

POST /v1/images/generations and /v1/images/edits answer with a PNG of the size asked (red;
an edit: green), as base64. GET /state: the last request of each address, as JSON.

    python3 aimock.py [port]       (0 or none: any free port, said on the first line)
"""
import base64
import json
import re
import struct
import sys
import zlib
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

last = {}


def png(w, h, rgb):
    raw = b''.join(b'\x00' + bytes(rgb) * w for _ in range(h))

    def chunk(t, d):
        c = struct.pack('>I', len(d)) + t + d
        return c + struct.pack('>I', zlib.crc32(t + d) & 0xffffffff)
    return (b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>IIBBBBB', w, h, 8, 2, 0, 0, 0)) +
            chunk(b'IDAT', zlib.compress(raw)) + chunk(b'IEND', b''))


def decide(msgs):
    """(what the service does: ('text', words) or ('tools', [(name, args)]))"""
    if not msgs:
        return ('text', 'nothing')
    m = msgs[-1]
    if m['role'] == 'tool':
        res = [x['content'] for x in msgs if x['role'] == 'tool' and x.get('round') == m.get('round')]
        return ('text', 'Done: ' + ' | '.join(res))
    t = m['text']
    if t.startswith('note: '):
        return ('tools', [('add_note', {'text': t[6:]})])
    if t.startswith('two: '):
        a, b = [x.strip() for x in t[5:].split(',', 1)]
        return ('tools', [('add_note', {'text': a}), ('add_note', {'text': b})])
    if t.startswith('tool: '):
        name, _, args = t[6:].partition(' ')
        return ('tools', [(name, json.loads(args or '{}'))])
    if t.startswith('click: '):
        return ('tools', [('ui_click', {'name': t[7:]})])
    return ('text', 'You said: ' + t + (' with a picture' if m.get('picture') else ''))


def openai_msgs(body):
    out = []
    rnd = 0
    for m in body['messages']:
        if m['role'] == 'system':
            continue
        if m['role'] == 'tool':
            out.append({'role': 'tool', 'content': m['content'], 'round': rnd})
            continue
        if m['role'] == 'assistant' and m.get('tool_calls'):
            rnd += 1
        c = m.get('content')
        pic = False
        if isinstance(c, list):
            pic = any(p.get('type') == 'image_url' for p in c)
            c = ' '.join(p.get('text', '') for p in c if p.get('type') == 'text')
        out.append({'role': m['role'], 'text': c or '', 'picture': pic})
    return out


def anthropic_msgs(body):
    out = []
    rnd = 0
    for m in body['messages']:
        c = m['content']
        if isinstance(c, str):
            out.append({'role': m['role'], 'text': c})
            continue
        if m['role'] == 'assistant':
            if any(p.get('type') == 'tool_use' for p in c):
                rnd += 1
            out.append({'role': 'assistant', 'text': ' '.join(p.get('text', '') for p in c if p['type'] == 'text')})
            continue
        res = [p for p in c if p.get('type') == 'tool_result']
        if res:
            for p in res:
                out.append({'role': 'tool', 'content': p['content'], 'round': rnd})
        else:
            out.append({'role': 'user', 'text': ' '.join(p.get('text', '') for p in c if p['type'] == 'text'),
                        'picture': any(p.get('type') == 'image' for p in c)})
    return out


class H(BaseHTTPRequestHandler):
    def log_message(self, *a):
        pass

    def reply(self, code, obj):
        b = json.dumps(obj).encode()
        self.send_response(code)
        self.send_header('Content-Type', 'application/json')
        self.send_header('Content-Length', str(len(b)))
        self.end_headers()
        self.wfile.write(b)

    def stream(self, content, stop, cut=False):
        # (0.99.42: Anthropic's answer as a stream of events, as the service sends it when asked:
        # the words in pieces, a tool's input as pieces of its JSON; the body ends as the
        # connection does)
        self.send_response(200)
        self.send_header('Content-Type', 'text/event-stream')
        if cut:
            self.send_header('Content-Length', '1000000')     # (0.99.62: more than comes)
        self.end_headers()

        def ev(name, obj):
            self.wfile.write(('event: %s\ndata: %s\n\n' % (name, json.dumps(obj))).encode())
            self.wfile.flush()
        ev('message_start', {'type': 'message_start', 'message': {'id': 'msg_1', 'content': []}})
        for i, b in enumerate(content):
            if b['type'] == 'text':
                ev('content_block_start', {'type': 'content_block_start', 'index': i,
                                           'content_block': {'type': 'text', 'text': ''}})
                t = b['text']
                for k in range(0, len(t), 5):
                    ev('content_block_delta', {'type': 'content_block_delta', 'index': i,
                                               'delta': {'type': 'text_delta', 'text': t[k:k + 5]}})
            else:
                ev('content_block_start', {'type': 'content_block_start', 'index': i,
                                           'content_block': {'type': 'tool_use', 'id': b['id'],
                                                             'name': b['name'], 'input': {}}})
                j = json.dumps(b['input'])
                half = len(j) // 2
                for piece in (j[:half], j[half:]):
                    ev('content_block_delta', {'type': 'content_block_delta', 'index': i,
                                               'delta': {'type': 'input_json_delta', 'partial_json': piece}})
            ev('content_block_stop', {'type': 'content_block_stop', 'index': i})
        if cut:
            self.close_connection = True
            return
        ev('message_delta', {'type': 'message_delta', 'delta': {'stop_reason': stop}})
        ev('message_stop', {'type': 'message_stop'})
        self.close_connection = True

    def do_GET(self):
        if self.path == '/state':
            self.reply(200, last)
        else:
            self.reply(404, {'error': {'message': 'no such page'}})

    def do_POST(self):
        n = int(self.headers.get('Content-Length', '0'))
        raw = self.rfile.read(n)
        path = self.path
        if path.endswith('/chat/completions'):
            body = json.loads(raw)
            last['chat'] = body
            last['auth'] = self.headers.get('Authorization', '')
            if (body.get('model', '').startswith('reasoner') and body.get('tools')
                    and body.get('reasoning_effort') != 'none'):
                # (a model that reasons, as OpenAI's newer ones: no function tools through chat
                # completions while it does)
                self.reply(400, {'error': {
                    'message': 'Function tools with reasoning are not supported for ' + body['model'] +
                               ' in /v1/chat/completions. Set reasoning_effort to none, or use /v1/responses.',
                    'type': 'invalid_request_error', 'param': 'reasoning_effort'}})
                return
            kind, what = decide(openai_msgs(body))
            if kind == 'text':
                msg = {'role': 'assistant', 'content': what}
            else:
                msg = {'role': 'assistant', 'content': None, 'tool_calls': [
                    {'id': 'call_%d' % i, 'type': 'function',
                     'function': {'name': nm, 'arguments': json.dumps(a)}} for i, (nm, a) in enumerate(what)]}
            self.reply(200, {'choices': [{'index': 0, 'message': msg}]})
        elif path.endswith('/messages'):
            body = json.loads(raw)
            last['messages'] = body
            last['key'] = self.headers.get('x-api-key', '')
            kind, what = decide(anthropic_msgs(body))
            if kind == 'text':
                content = [{'type': 'text', 'text': what}]
            else:
                content = [{'type': 'text', 'text': 'On it.'}] + [
                    {'type': 'tool_use', 'id': 'toolu_%d' % i, 'name': nm, 'input': a}
                    for i, (nm, a) in enumerate(what)]
            stop = 'tool_use' if kind == 'tools' else 'end_turn'
            if body.get('stream'):
                self.stream(content, stop, body.get('model') == 'cut')
            else:
                self.reply(200, {'content': content, 'stop_reason': stop})
        elif path.endswith('/images/generations'):
            body = json.loads(raw)
            last['generations'] = body
            w, h = [int(x) for x in body['size'].split('x')]
            self.reply(200, {'data': [{'b64_json': base64.b64encode(png(w, h, (220, 30, 30))).decode(),
                                       'revised_prompt': 'a picture of ' + body['prompt']}]})
        elif path.endswith('/images/edits'):
            ct = self.headers.get('Content-Type', '')
            m = re.search(r'boundary=(.+)', ct)
            parts = {}
            if m:
                for p in raw.split(b'--' + m.group(1).encode()):
                    nm = re.search(rb'name="([^"]+)"', p)
                    if nm and b'\r\n\r\n' in p:
                        parts[nm.group(1).decode()] = p.split(b'\r\n\r\n', 1)[1][:-2]
            last['edits'] = {k: (v.decode() if k not in ('image', 'mask') else len(v)) for k, v in parts.items()}
            last['edits']['pngs'] = sum(1 for k in ('image', 'mask') if parts.get(k, b'')[:4] == b'\x89PNG')
            w, h = [int(x) for x in parts.get('size', b'1024x1024').decode().split('x')]
            self.reply(200, {'data': [{'b64_json': base64.b64encode(png(w, h, (30, 200, 30))).decode()}]})
        else:
            self.reply(404, {'error': {'message': 'no such address: ' + path}})


port = int(sys.argv[1]) if len(sys.argv) > 1 else 0
srv = ThreadingHTTPServer(('127.0.0.1', port), H)
print(srv.server_address[1], flush=True)
srv.serve_forever()
