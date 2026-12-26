const h = location.hash.slice(1);
const go = document.getElementById('go');
if (/^[\w-]{40,100000}$/.test(h)) { go.href = 'humdono://u?d=' + h; location.href = go.href; }
else go.closest('main').innerHTML = '<h1>Link adhoora hai</h1><p>Partner se poora message dobara bhejne ko kaho.</p>';
