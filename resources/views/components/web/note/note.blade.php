@props(['svgIconPath'])

<div {{ $attributes->class(['note']) }}>
    <x-svg-icon :path="$svgIconPath" />
    <div class="note-content">
        {{ $slot }}
    </div>
</div>
