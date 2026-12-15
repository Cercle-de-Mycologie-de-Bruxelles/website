function handleImageError(event: Event) {
  const target = event.target as HTMLImageElement;
  if (!target || target.tagName !== 'IMG') {
    return;
  }

  if (target.classList.contains('banner-link__illustration')) {
      target.closest('.illustration-container')?.classList.add('image-error');
  }
}

document.addEventListener('error', handleImageError, true);
