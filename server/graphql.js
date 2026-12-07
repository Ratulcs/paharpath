const { GraphQLError } = require('graphql');

const typeDefs = `#graphql
  type Place {
    id: ID!
    name: String!
    district: String!
    upazila: String
    type: String
    category: String
    entryFee: Float
    latitude: Float
    longitude: Float
    price: Float
  }

  type Waterfall {
    id: ID!
    name: String!
    district: String!
    upazila: String
    type: String
    category: String
    entryFee: Float
    latitude: Float
    longitude: Float
    price: Float
  }

  type Food {
    id: ID!
    name: String!
    district: String!
    upazila: String
    type: String
    category: String
    entryFee: Float
    latitude: Float
    longitude: Float
    price: Float
  }

  type Restaurant {
    id: ID!
    name: String!
    district: String!
    upazila: String
    type: String
    category: String
    entryFee: Float
    latitude: Float
    longitude: Float
    price: Float
  }

  type Hotel {
    id: ID!
    name: String!
    district: String!
    upazila: String
    type: String
    category: String
    entryFee: Float
    latitude: Float
    longitude: Float
    price: Float
  }

  type Vehicle {
    id: ID!
    name: String!
    district: String!
    upazila: String
    type: String
    category: String
    entryFee: Float
    latitude: Float
    longitude: Float
    price: Float
  }

  type PlaceConnection {
    items: [Place!]!
    totalPages: Int!
    currentPage: Int!
  }

  type WaterfallConnection {
    items: [Waterfall!]!
    totalPages: Int!
    currentPage: Int!
  }

  type FoodConnection {
    items: [Food!]!
    totalPages: Int!
    currentPage: Int!
  }

  type RestaurantConnection {
    items: [Restaurant!]!
    totalPages: Int!
    currentPage: Int!
  }

  type HotelConnection {
    items: [Hotel!]!
    totalPages: Int!
    currentPage: Int!
  }

  type VehicleConnection {
    items: [Vehicle!]!
    totalPages: Int!
    currentPage: Int!
  }

  type SearchResult {
    id: ID!
    kind: String!
    name: String!
    district: String!
    upazila: String
    type: String
    category: String
    entryFee: Float
    latitude: Float
    longitude: Float
    price: Float
  }

  type Query {
    places(district: String, type: String, page: Int, limit: Int): PlaceConnection!
    place(id: ID!): Place
    waterfalls(district: String, page: Int, limit: Int): WaterfallConnection!
    foods(district: String, page: Int, limit: Int): FoodConnection!
    restaurants(district: String, page: Int, limit: Int): RestaurantConnection!
    hotels(district: String, page: Int, limit: Int): HotelConnection!
    vehicles(district: String, page: Int, limit: Int): VehicleConnection!
    search(term: String!): [SearchResult!]!
  }
`;

const collectionTypes = {
  places: 'Place',
  waterfalls: 'Waterfall',
  foods: 'Food',
  restaurants: 'Restaurant',
  hotels: 'Hotel',
  vehicles: 'Vehicle',
};

function inputError(message) {
  return new GraphQLError(message, {
    extensions: { code: 'BAD_USER_INPUT' },
  });
}

function pageOptions(page, limit) {
  const currentPage = page ?? 1;
  const pageSize = limit ?? 5;
  if (!Number.isInteger(currentPage) || currentPage < 1) {
    throw inputError('page must be a positive integer.');
  }
  if (!Number.isInteger(pageSize) || pageSize < 1 || pageSize > 100) {
    throw inputError('limit must be an integer between 1 and 100.');
  }
  return { currentPage, pageSize };
}

function filterDistrict(items, district) {
  if (district == null) return items;
  const normalizedDistrict = district.trim().toLowerCase();
  if (!normalizedDistrict) {
    throw inputError('district must not be empty.');
  }
  if (!items.some((item) => item.district.toLowerCase() === normalizedDistrict)) {
    throw inputError(`Unknown district "${district}".`);
  }
  return items.filter(
    (item) => item.district.toLowerCase() === normalizedDistrict,
  );
}

function stableId(collection, item) {
  if (item.id !== undefined && item.id !== null) return String(item.id);
  const slug = `${item.district}-${item.name}`
    .normalize('NFKD')
    .replace(/[\u0300-\u036f]/g, '')
    .replace(/[^a-zA-Z0-9]+/g, '-')
    .replace(/^-|-$/g, '')
    .toLowerCase();
  return `${collection}-${slug}`;
}

function toGraphqlItem(collection, item) {
  return {
    ...item,
    id: stableId(collection, item),
    type: item.type ?? item.category ?? null,
    category: item.category ?? item.type ?? null,
  };
}

function connection(collection, args, typeFilter) {
  const { currentPage, pageSize } = pageOptions(args.page, args.limit);
  let items = filterDistrict(collection, args.district);
  if (typeFilter != null) {
    if (!typeFilter.trim()) throw inputError('type must not be empty.');
    items = items.filter((item) => {
      const type = item.type ?? item.category;
      return typeof type === 'string' &&
        type.toLowerCase() === typeFilter.toLowerCase();
    });
  }

  const totalPages = Math.max(1, Math.ceil(items.length / pageSize));
  const offset = (currentPage - 1) * pageSize;
  return {
    items: items
      .slice(offset, offset + pageSize)
      .map((item) => toGraphqlItem('places', item)),
    totalPages,
    currentPage,
  };
}

function categoryConnection(data, collectionName, args) {
  const { currentPage, pageSize } = pageOptions(args.page, args.limit);
  const items = filterDistrict(data[collectionName], args.district);
  const totalPages = Math.max(1, Math.ceil(items.length / pageSize));
  const offset = (currentPage - 1) * pageSize;
  return {
    items: items
      .slice(offset, offset + pageSize)
      .map((item) => toGraphqlItem(collectionName, item)),
    totalPages,
    currentPage,
  };
}

function createResolvers(data) {
  return {
    Query: {
      places: (_, args) => connection(data.places, args, args.type),
      place: (_, { id }) => {
        if (!String(id).trim()) throw inputError('id must not be empty.');
        const found = data.places.find(
          (item) => stableId('places', item) === String(id),
        );
        return found ? toGraphqlItem('places', found) : null;
      },
      waterfalls: (_, args) => categoryConnection(data, 'waterfalls', args),
      foods: (_, args) => categoryConnection(data, 'foods', args),
      restaurants: (_, args) => categoryConnection(data, 'restaurants', args),
      hotels: (_, args) => categoryConnection(data, 'hotels', args),
      vehicles: (_, args) => categoryConnection(data, 'vehicles', args),
      search: (_, { term }) => {
        const normalizedTerm = term.trim().toLowerCase();
        if (!normalizedTerm) throw inputError('term must not be empty.');

        return Object.entries(collectionTypes).flatMap(
          ([collectionName, kind]) =>
            data[collectionName]
              .filter((item) =>
                [
                  item.name,
                  item.district,
                  item.upazila,
                  item.type,
                  item.category,
                ]
                  .filter((value) => typeof value === 'string')
                  .some((value) =>
                    value.toLowerCase().includes(normalizedTerm),
                  ),
              )
              .map((item) => ({
                ...toGraphqlItem(collectionName, item),
                kind,
              })),
        );
      },
    },
  };
}

module.exports = { typeDefs, createResolvers };
