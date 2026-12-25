(() => {
  const notes = [...document.querySelectorAll('.notas details')];
  const button = document.querySelector('[data-abrir]');
  const open = button.textContent;
  const update = () => { button.textContent = notes.every((note) => note.open) ? button.dataset.fecharTexto : open; };
  button.addEventListener('click', () => {
    const value = !notes.every((note) => note.open);
    notes.forEach((note) => { note.open = value; });
    update();
  });
  notes.forEach((note) => note.addEventListener('toggle', update));

  // Um endereço como novidades/#v5-1-0 já abre a versão
  const show = () => {
    const note = document.getElementById(location.hash.slice(1));
    if (note?.matches('details')) { note.open = true; note.scrollIntoView(); }
  };
  window.addEventListener('hashchange', show);
  show();

  document.querySelectorAll('[data-idioma]').forEach((item) => item.addEventListener('click', () => {
    try { localStorage.setItem('music-time-idioma', item.dataset.idioma); } catch { /* sem armazenamento */ }
  }));
})();
