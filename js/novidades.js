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

  // A barra flutuante só aparece depois que o topo da página sai da tela
  new IntersectionObserver(([entry]) => {
    document.querySelector('.doca').toggleAttribute('data-visivel', !entry.isIntersecting);
  }, { rootMargin: '0px 0px 1000000px 0px' }).observe(document.querySelector('.notas-topo'));

  const root = document.documentElement;
  const theme = document.querySelector('.doca-tema');
  const label = () => {
    const dark = root.dataset.temaPagina === 'escuro';
    theme.setAttribute('aria-label', dark ? theme.dataset.paraClaro : theme.dataset.paraEscuro);
    document.querySelector('meta[name="theme-color"]').content = dark ? '#2B2620' : '#F4F0E8';
  };
  theme.addEventListener('click', () => {
    if (root.dataset.temaPagina === 'escuro') delete root.dataset.temaPagina;
    else root.dataset.temaPagina = 'escuro';
    try { localStorage.setItem('music-time-tema', root.dataset.temaPagina || 'claro'); } catch { /* sem armazenamento */ }
    label();
  });
  label();

  document.querySelectorAll('[data-idioma]').forEach((item) => item.addEventListener('click', () => {
    try { localStorage.setItem('music-time-idioma', item.dataset.idioma); } catch { /* sem armazenamento */ }
  }));
})();
