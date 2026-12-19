_function_exists() {
	case "$(LC_ALL=C command -V "$1" 2>/dev/null || true)" in
		*" is a function"*|*" is a shell function"*) return 0 ;;
		*) return 1 ;;
	esac
}
