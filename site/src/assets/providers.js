(() => {
  const filter = document.querySelector('.provider-filter');
  const input = filter.querySelector('input');
  const rows = document.querySelectorAll('#provider-table tbody tr');
  function update() {
    const query = input.value.trim().toLowerCase();
    let count = 0;
    rows.forEach((row) => {
      const name = row.querySelector('th a') || row.querySelector('th');
      row.hidden = !name.textContent.toLowerCase().includes(query);
      if (!row.hidden) count++;
    });
    filter.querySelector('output').value = !query ? '' : count === 0 ? 'No matches. Try another name or clear the search.'
      : count === 1 ? '1 match' : count + ' matches';
  }
  filter.hidden = false;
  input.addEventListener('input', update);
  window.addEventListener('pageshow', update);
})();
