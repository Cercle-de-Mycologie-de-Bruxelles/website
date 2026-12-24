<?php

declare(strict_types=1);

namespace App\Services;

use Illuminate\Contracts\Cache\LockTimeoutException;
use Illuminate\Contracts\Session\Session;
use Illuminate\Support\Facades\Cache;

/**
 * Class HeaderImageDeckService
 *
 * Service class responsible for managing the deck of header images.
 */
class HeaderImageDeckService
{
    /**
     * Get the next item from the deck of header images.
     * @param array<int, array{url: string, title: string, author: string}> $items
     * @return array{url: string, title: string, author: string}|null
     */
    public function nextItem(
        Session $session,
        string $sessionKey,
        array $items,
        ?string $currentUrl = null
    ): ?array {
        if ($items === []) {
            return null;
        }

        $lock = Cache::lock('deck:' . $session->getId() . ':' . md5($sessionKey), 5);

        try {
            return $lock->block(
                5,
                fn (): array => $this->drawNextItem($session, $sessionKey, $items, $currentUrl)
            );
        } catch (LockTimeoutException $e) {
            \Log::error('Failed to acquire lock for deck: ' . $e->getMessage());
            return null;
        }
    }

    /**
     * Draw the next item from the deck, ensuring that the same item is not shown consecutively.
     * @param array<int, array{url: string, title: string, author: string}> $items
     * @return array{url: string, title: string, author: string}
     */
    private function drawNextItem(
        Session $session,
        string $sessionKey,
        array $items,
        ?string $currentUrl
    ): array {
        $remaining = $session->get($sessionKey, []);

        // refill and shuffle once all items in the session have been shown
        if (!is_array($remaining) || $remaining === []) {
            $remaining = array_keys($items);
            shuffle($remaining);
        }

        $pickedIndex = 0;

        // if the current URL is the same as the first item in the remaining list, pick the next one to avoid repetition
        if (
            count($remaining) > 1
            && $currentUrl !== null
            && $items[$remaining[0]]['url'] === $currentUrl
        ) {
            $pickedIndex = 1;
        }

        $selectedKey = $remaining[$pickedIndex];
        array_splice($remaining, $pickedIndex, 1);

        $session->put($sessionKey, $remaining);

        return $items[$selectedKey];
    }
}