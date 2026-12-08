/**
 * The one breakpoint for phone layouts: narrow, or a short touch screen, which is a phone on its side. Tablets and
 * desktops never match it. Stylesheets repeat it as `@media (max-width: 640px), (max-height: 480px) and (pointer: coarse)`;
 * keep the two the same.
 */
export const PHONE_QUERY = "(max-width: 640px), (max-height: 480px) and (pointer: coarse)";
