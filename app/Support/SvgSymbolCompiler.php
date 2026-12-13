<?php

namespace App\Support;

use Illuminate\Support\Facades\File;

/**
 * Compile an SVG file into a symbol element with the given id.
 */
class SvgSymbolCompiler
{
    /**
     * Compile an SVG file into a symbol element with the given id.
     */
    public static function compile(string $path, string $id): string
    {
        $fullPath = resource_path('svg/' . $path);

        if (! File::exists($fullPath)) {
            return '';
        }

        $content = File::get($fullPath);

        // convert root svg tag to symbol tag with specified id
        $symbol = preg_replace('/<svg\b([^>]*)>/i', '<symbol id="' . $id . '"$1>', $content, 1);

        return preg_replace('/<\/svg>\s*$/i', '</symbol>', $symbol, 1);
    }
}