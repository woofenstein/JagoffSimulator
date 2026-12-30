// Keeps the map as it was last drawn, so that moving it costs little: what is drawn already is moved along, and
// only the strips that come into the window are drawn. Once the map stands still it is drawn afresh, since
// the moved picture may be up to half a dot out of place. The notes and the rulers go over it, in draw().

const STILL_MS = 150;

function newSheet() {
	return document.createElement("canvas").getContext("2d");
}

// `x`, `y` is the place at the top left corner of the picture. `key` is all else that it shows.
const picture = { key: "", x: 0, y: 0, now: newSheet(), next: newSheet(), timer: 0 };

function pictureKey() {
	const shownLayers = Object.keys(layers).filter((name) => name !== "notes" && layers[name]);
	return [view.scale, canvas.width, canvas.height, shade && shade.complete, streetStrength(), trip.start?.number, trip.end?.number, trip.by, ...shownLayers].join();
}

function drawMap() {
	const { width, height } = canvas;
	if (!width || !height) return;
	const dots = view.scale * size.dots;
	const right = Math.round((picture.x - view.x) * dots);
	const down = Math.round((picture.y - view.y) * dots);
	const key = pictureKey();
	if (key !== picture.key || Math.abs(right) >= width || Math.abs(down) >= height) {
		clearTimeout(picture.timer);
		Object.assign(picture, { key, x: view.x, y: view.y });
		for (const sheet of [picture.now, picture.next]) {
			if (sheet.canvas.width !== width) sheet.canvas.width = width;
			if (sheet.canvas.height !== height) sheet.canvas.height = height;
		}
		paint(0, 0, width, height);
	} else if (right || down) {
		[picture.now, picture.next] = [picture.next, picture.now];
		picture.now.drawImage(picture.next.canvas, right, down);
		picture.x -= right / dots;
		picture.y -= down / dots;
		if (right) paint(right > 0 ? 0 : width + right, 0, Math.abs(right), height);
		if (down) paint(0, down > 0 ? 0 : height + down, width, Math.abs(down));
		clearTimeout(picture.timer);
		picture.timer = setTimeout(drawAfresh, STILL_MS);
	}
	ctx.setTransform(1, 0, 0, 1, 0, 0);
	ctx.drawImage(picture.now.canvas, 0, 0);
}

function drawAfresh() {
	picture.key = "";
	redraw();
}

// Draws one part of the picture, given in the screen's own dots.
function paint(left, top, width, height) {
	const { x, y } = view;
	view.x = picture.x;
	view.y = picture.y;
	const dots = view.scale * size.dots;
	painted = [view.x + left / dots, view.y + top / dots, view.x + (left + width) / dots, view.y + (top + height) / dots];
	ctx = picture.now;
	ctx.save();
	ctx.setTransform(1, 0, 0, 1, 0, 0);
	ctx.beginPath();
	ctx.rect(left, top, width, height);
	ctx.clip();
	drawEverythingFixed();
	ctx.restore();
	ctx = windowCtx;
	view.x = x;
	view.y = y;
}
