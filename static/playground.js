// The page of the playground: the editor (Tab indents, Ctrl+Enter runs), the examples, the runs
// (POST /run of the server, see src/playground.kj) and the links that share a program, which hold
// the program itself (after #code=), so that nothing is kept on the server.
'use strict';

const server = document.querySelector('meta[name="playground-server"]').content.replace(/\/$/, '');
const code = document.getElementById('code');
const run = document.getElementById('run');
const example = document.getElementById('example');
const share = document.getElementById('share');
const note = document.getElementById('note');
const status = document.getElementById('status');
const stdout = document.getElementById('stdout');
const stderr = document.getElementById('stderr');

// Text to the URL-safe base64 of its UTF-8, and back.
function encode(text) {
    const bytes = new TextEncoder().encode(text);
    let binary = '';
    for (const byte of bytes) binary += String.fromCharCode(byte);
    return btoa(binary).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
}

function decode(encoded) {
    const binary = atob(encoded.replace(/-/g, '+').replace(/_/g, '/'));
    return new TextDecoder().decode(Uint8Array.from(binary, (c) => c.charCodeAt(0)));
}

async function loadExample(name) {
    const response = await fetch(`examples/${name}.kj`);
    if (!response.ok) throw new Error(`the example ${name} is not there`);
    code.value = await response.text();
}

function show(message, failed) {
    status.textContent = message;
    status.classList.toggle('failed', failed);
}

// What the status line says of a run.
function verdict(result) {
    const cut = result.cut ? ' Its output was cut: it wrote too much.' : '';
    if (result.step === 'compile') {
        if (result.timedOut) return ['The program took too long to compile.', true];
        return ['The program does not compile.' + cut, true];
    }
    if (result.timedOut) return ['The program was stopped: it ran for too long.' + cut, true];
    if (result.status === 0) return ['The program ended.' + cut, false];
    return [`The program ended with the exit code ${result.status}.` + cut, true];
}

async function runProgram() {
    run.disabled = true;
    show('Compiling and running...', false);
    stdout.textContent = '';
    stderr.textContent = '';
    try {
        const response = await fetch(`${server}/run`, {
            method: 'POST',
            headers: { 'content-type': 'application/json' },
            body: JSON.stringify({ code: code.value }),
        });
        const result = await response.json();
        if (!response.ok) {
            show(result.error || `The server answered ${response.status}.`, true);
            return;
        }
        stdout.textContent = result.stdout;
        stderr.textContent = result.stderr;
        const [message, failed] = verdict(result);
        show(message, failed);
    } catch (error) {
        show(`The server could not be reached (${error.message}).`, true);
    } finally {
        run.disabled = false;
    }
}

async function shareProgram() {
    const link = `${location.origin}${location.pathname}#code=${encode(code.value)}`;
    history.replaceState(null, '', link);
    try {
        await navigator.clipboard.writeText(link);
        note.textContent = 'The link to this program is copied.';
    } catch {
        note.textContent = 'The link to this program is in the address bar.';
    }
}

code.addEventListener('keydown', (event) => {
    if (event.key === 'Enter' && (event.ctrlKey || event.metaKey)) {
        event.preventDefault();
        runProgram();
        return;
    }
    if (event.key === 'Tab' && !event.shiftKey) {
        event.preventDefault();
        // As typed, so that the browser can undo it.
        document.execCommand('insertText', false, '    ');
    }
});

code.addEventListener('input', () => {
    note.textContent = '';
});

run.addEventListener('click', runProgram);
share.addEventListener('click', shareProgram);
example.addEventListener('change', () => {
    loadExample(example.value).catch((error) => show(error.message, true));
    history.replaceState(null, '', location.pathname);
});

// A shared program, or the first example.
const shared = location.hash.match(/^#code=([A-Za-z0-9_-]*)$/);
if (shared) {
    try {
        code.value = decode(shared[1]);
    } catch {
        show('The link does not hold a program.', true);
    }
} else {
    loadExample(example.value).catch((error) => show(error.message, true));
}
