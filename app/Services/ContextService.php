<?php

declare(strict_types=1);

namespace App\Services;

use App\Enums\PageContext;
use Illuminate\View\View;

/**
 * Class ContextService
 *
 * A service that provides methods to determine the context of a page and to check if a navigation item matches the current context.
 */
class ContextService
{
    /**
     * Get the current page context based on the request.
     *
     * @return array<PageContext> The current page context(s).
     */
    public function getPageContext(View $view): array
    {
        $context = [PageContext::ALL];

        if (str_starts_with($view->getName(), 'errors.')) {
            $context[] = PageContext::ERROR;
        }
        else {
            $context[] = PageContext::DEFAULT;
        }

        return $context;
    }

    /**
     * Check if any of the contexts in $itemContext match any of the contexts in $currentContext.
     *
     * @param array<PageContext> $itemContext The contexts associated with a navigation item.
     * @param array<PageContext> $currentContext The current page contexts.
     * @return bool true if there is a match, false otherwise
     */
    public function matchesAnyContext(array $itemContext, array $currentContext): bool
    {
        foreach ($itemContext as $context) {
            if (in_array($context, $currentContext, true)) {
                return true;
            }
        }
        return false;
    }
}