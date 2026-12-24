@props([
    'title' => '',
    'imageUrl' => '',
    'imageAuthor' => '', // only with catalog
    'isCatalog' => false,
    'simplified' => false,
])

@if(!$simplified)
    <x-web.header.hero
        :title="$title"
        :image-url="$imageUrl"
        :image-author="$imageAuthor"
        :is-catalog="$isCatalog"
    />
@endif
<x-web.header.nav
    :links="$navigationLinks"
    :is-catalog="$isCatalog"
    :simplified="$simplified"
/>
