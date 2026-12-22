<?php

namespace App\Enums;

/**
 * Enum PageContext
 *
 * This enum represents the different contexts in which a page can be displayed.
 */
enum PageContext: string
{
    case DEFAULT = 'default'; // The default context for standard pages.
    case ERROR = 'error'; // The context for error pages (e.g., 404, 500).
    case ALL = 'all'; // A context that applies to all pages, regardless of their specific type.
}