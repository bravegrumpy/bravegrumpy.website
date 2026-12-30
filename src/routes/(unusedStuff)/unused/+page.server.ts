import links from '$lib/utils/data.js';
import { error } from '@sveltejs/kit';

import type { PageServerLoad } from './$types';

export const load: PageServerLoad = () => {
    if (!links) {
        error(500, "Links not found");
    }
    const writing = links.find((link) => link.href === '/writing');

    if (!writing) {
        error(404, "Writing page data not found");
    }
    if (!writing.subnav) {
        error(404, "Writing Sub page data not found")
    }
    const fantasy = writing.subnav.find((page) => page.href === '/writing/huetopia')
    if (!fantasy) {
        error(404, "Huetopia page data not found")
    }

    return {
        page: fantasy,
        subNav: fantasy.subnav
    };
}