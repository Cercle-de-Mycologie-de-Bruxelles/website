<?php

declare(strict_types=1);

namespace App\Navigation;

/**
 * Class NavigationRegistry
 *
 * A registry for managing navigation items in the application.
 */
final class NavigationRegistry
{
    /**
     * @var array<string, NavigationItem>
     */
    private array $items = [];

    /**
     * Register a navigation item.
     *
     * @param NavigationItem $item
     * @return self
     */
    public function register(NavigationItem $item): self
    {
        if (isset($this->items[$item->route])) {
            throw new \InvalidArgumentException(
                sprintf('A navigation item with the route "%s" is already registered.', $item->route)
            );
        }

        $this->items[$item->route] = $item;

        return $this;
    }

    /**
     * Get all registered navigation items.
     *
     * @return array<string, NavigationItem>
     */
    public function getItems(): array
    {
        return $this->items;
    }
}