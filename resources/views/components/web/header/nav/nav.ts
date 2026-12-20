/**
 * Initializes the navbar controls.
 */
export function initNavbarControls() {
    const navbar = document.querySelector('.navbar') as HTMLElement;
    const toggleButton = navbar.querySelector('.navbar__toggle-burger') as HTMLElement;
    const navMenu = navbar.querySelector('.navbar__menu') as HTMLElement;

    /**
     * Handles the click event for the toggle button.
     */
    function handleToggleClick() {
        navMenu.classList.toggle('active');
    }

    /**
     * Handles the click event for clicks outside the navbar.
     */
    function handleOutsideClick(event: MouseEvent) {
        if (!navbar.contains(event.target as Node)) {
            navMenu.classList.remove('active');
        }
    }

    /**
     * Handles the keydown event for the Escape key.
     */
    function handleKeyPress(event: KeyboardEvent) {
        if (event.key === 'Escape') {
            navMenu.classList.remove('active');
        }
    }

    toggleButton.addEventListener('click', handleToggleClick);
    document.addEventListener('click', handleOutsideClick);
    document.addEventListener('keydown', handleKeyPress);
}
