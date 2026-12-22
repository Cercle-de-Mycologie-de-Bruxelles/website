<?php

namespace App\View\Composers;
use Illuminate\View\View;

/**
 * Interface Composer
 *
 * Defines a contract for view composers.
 */
interface Composer
{
    /**
     * Compose the view with necessary data.
     *
     * @param View $view
     */
    public function compose(View $view): void;
}