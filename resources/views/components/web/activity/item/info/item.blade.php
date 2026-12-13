@props(['svgIconPath'])

<li class="info">
    <x-svg-icon :path="$svgIconPath"/>
    {!! $slot !!}
</li>
