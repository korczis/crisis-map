// The browser entry of every page (site-kit ui/app.js): Alpine, self-hosted beside this file as
// alpine.esm.js, with the theme store and the site's own components.
import Alpine from './alpine.esm.js';
import { boot } from './theme.mjs';

// The capabilities filter: a card stays visible when its name, summary or tags contain the query.
// The static page lists every capability; the filter only hides cards.
Alpine.data('filter', () => ({
  q: '',
  shows(text) {
    return text.includes(this.q.trim().toLowerCase());
  },
  get count() {
    return [...this.$root.querySelectorAll('[data-search]')]
      .filter((el) => this.shows(el.dataset.search)).length;
  },
}));

boot(Alpine, window);
