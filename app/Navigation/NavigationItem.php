<?php

declare(strict_types=1);

namespace App\Navigation;

use App\Enums\PageContext;
use Illuminate\Support\Facades\Route;
use InvalidArgumentException;

/**
 * Class NavigationItem
 *
 * Represents a navigation item in the application.
 */
readonly class NavigationItem
{
    /**
     * NavigationItem constructor.
     *
     * @param string $label The label for the navigation item.
     * @param string $route The route name for the navigation item.
     * @param string $icon The icon associated with the navigation item.
     * @param array<string> $activePatterns Optional route patterns to determine if the item is active.
     * @param bool $requiresAuth Indicates if the navigation item requires authentication.
     * @param array<PageContext> $context The context(s) in which the navigation item should be displayed.
     *
     * @throws InvalidArgumentException if the icon is not provided for navigation items with default context.
     */
    public function __construct(
        public string $label,
        public string $route,
        public string $icon = '',
        public array $activePatterns = [],
        public bool $requiresAuth = false,
        public array $context = [PageContext::DEFAULT],
    ) {
        if (in_array(PageContext::DEFAULT, $this->context) && $this->icon == '') {
            throw new InvalidArgumentException(
                sprintf('Icon is required for navigation items with default context. (Label: %s, Route: %s)', $this->label, $this->route)
            );
        }
    }

    /**
     * Get the URL for the navigation item.
     *
     * @return string the URL for the navigation item
     */
    public function url(): string
    {
        return route($this->route, [], false);
    }

    /**
     * Determine if the navigation item exists.
     *
     * @return bool true if the navigation item exists, false otherwise
     */
    public function exists(): bool
    {
        return Route::has($this->route);
    }

    /**
     * Determine if the navigation item is current based on the current route.
     *
     * @return bool true if the navigation item is current, false otherwise
     */
    public function isCurrentPage(): bool
    {
        $patterns = $this->activePatterns !== [] ? $this->activePatterns : [$this->route];

        foreach ($patterns as $pattern) {
            if (request()->routeIs($pattern)) {
                return true;
            }
        }

        // handle / and /index.php
        if ($this->route === 'home') {
            $path = trim(request()->getPathInfo(), '/');

            return in_array($path, ['', 'index.php'], true);
        }

        return false;
    }
}