const tf = require('@tensorflow/tfjs');

// Sample data: [days, people, hotelLevel 1-3] -> trip cost (thousand BDT)
const xs = [];
const ys = [];
for (let i = 0; i < 300; i++) {
  const days = 1 + Math.floor(Math.random() * 7);
  const people = 1 + Math.floor(Math.random() * 6);
  const hotel = 1 + Math.floor(Math.random() * 3);
  const cost =
    (days * people * 700 + days * hotel * 1500 + 2000 +
      (Math.random() - 0.5) * 800) / 1000;
  xs.push([days / 7, people / 6, hotel / 3]);
  ys.push([cost]);
}

const model = tf.sequential();
model.add(tf.layers.dense({ inputShape: [3], units: 16, activation: 'relu' }));
model.add(tf.layers.dense({ units: 8, activation: 'relu' }));
model.add(tf.layers.dense({ units: 1 }));
model.compile({ optimizer: tf.train.adam(0.01), loss: 'meanSquaredError' });

function predict(days, people, hotel) {
  const input = tf.tensor2d([[days / 7, people / 6, hotel / 3]]);
  const out = model.predict(input).dataSync()[0];
  return Math.round(out * 1000);
}

async function main() {
  console.log('Training TensorFlow.js budget model...');
  await model.fit(tf.tensor2d(xs), tf.tensor2d(ys), {
    epochs: 150,
    batchSize: 32,
    verbose: 0,
    callbacks: {
      onEpochEnd: (epoch, logs) => {
        if ((epoch + 1) % 50 === 0) {
          console.log(`Epoch ${epoch + 1}: loss = ${logs.loss.toFixed(4)}`);
        }
      },
    },
  });

  const cases = [[2, 2, 1], [3, 4, 2], [5, 3, 3]];
  for (const [d, p, h] of cases) {
    console.log(`${d} days, ${p} people, hotel ${h} -> ~${predict(d, p, h)} BDT`);
  }
}

main();