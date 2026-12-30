import links from '$lib/utils/data.js';
type linkType = typeof links;
import { error } from '@sveltejs/kit';

import static_header_data from "$lib/utils/static_headers.json";

export type StaticReqRes = typeof static_header_data;

import type { LayoutServerLoad } from './$types';

export const load: LayoutServerLoad = async ({ request }: { request: Request }) => {

    if (!links) {
        error(404, { message: 'The page you are looking for does not exist' });
    }
    if (!request) {
        error(500, 'There was an internal error')
    }

    const userAgent: string = request.headers.get('user-agent')
        ?? static_header_data.Request.Headers['User-Agent'];

    return {
        userAgent,
        pages: links.map((link) => ({
            id: link.id,
            href: link.href,
            text: link.text,
            pageTitle: link.pageTitle,
            pageSubtitle: link.pageSubtitle
        }))
    };
}

// export const prerender = true;