<?php

declare(strict_types=1);

namespace App\Header;

/**
 * Class Catalog
 *
 * Class that represents a collection of catalog entries for the header.
 */
final readonly class Catalog
{

    /**
     * Catalog constructor.
     * @param array $entries
     */
    public function __construct(
        private array $entries,
    )
    {}

    /**
     * Create a Catalog instance from the configuration.
     * @param string $configKey
     * @return self
     */
    public static function fromConfig(string $configKey): self
    {
        $entries = config($configKey, []);

        return new self($entries);
    }

    /**
     * Get the catalog items as an array.
     * @return array
     */
    public function items(): array
    {
        return array_map([self::class, 'mapEntry'], $this->entries);
    }

    /**
     * Map a single catalog entry to its array representation.
     * @param array $entry
     * @return array
     */
    static private function mapEntry(array $entry): array
    {
        return [
            'url' => asset($entry['path'] ?? ''),
            'title' => $entry['title'] ?? '',
            'author' => $entry['author'] ?? '',
        ];
    }
}