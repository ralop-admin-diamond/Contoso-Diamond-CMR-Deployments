let count = 0;
document.getElementById('counter').addEventListener('click', () => {
  document.getElementById('result').textContent = `Button clicked ${++count} times.`;
});
