// Release dates are calendar days in the schedule's time zone.
window.releaseCalendarDate = (function () {
  var zone = (window.CALENDAR_DATA || {}).timezone || 'America/New_York';
  var formatter = new Intl.DateTimeFormat('en-US', {
    timeZone: zone, year: 'numeric', month: 'numeric', day: 'numeric'
  });
  function today() {
    var values = {};
    formatter.formatToParts(new Date()).forEach(function (part) { values[part.type] = part.value; });
    return { y: +values.year, m: +values.month, d: +values.day };
  }
  function onChange(callback) {
    var previous = today();
    function check() {
      var current = today();
      if (current.y === previous.y && current.m === previous.m && current.d === previous.d) return;
      var old = previous;
      previous = current;
      callback(current, old);
    }
    window.setInterval(check, 60000);
    document.addEventListener('visibilitychange', check);
    window.addEventListener('pageshow', check);
  }
  return { today: today, onChange: onChange };
})();
