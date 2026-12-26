const h = location.hash.slice(1);
const go = document.getElementById('go');
if (/^[\w-]{40,100000}$/.test(h)) { go.href = 'humdono://u?d=' + h; location.href = go.href; }
else go.closest('main').innerHTML = '<h1>This link is incomplete</h1><p>Ask your partner to send the whole message again.</p>';
