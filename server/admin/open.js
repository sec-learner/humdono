const h = location.hash.slice(1), go = document.getElementById('go'), join = location.pathname === '/j';
if ((join ? /^[\w-]{22}$/ : /^[\w-]{40,100000}$/).test(h)) { go.href = `humdono://${join ? 'j' : 'u'}?d=${h}`; location.href = go.href; }
else go.closest('main').innerHTML = `<h1>This link is incomplete</h1><p>Ask your partner to send ${join ? 'a new link' : 'the whole message again'}.</p>`;
